import Foundation
import Observation

@MainActor
@Observable
public final class ScoresModel {
    private let store: ScoreStore
    private var syncObserver: NSObjectProtocol?
    public var onScoreRecorded: (@MainActor (ScoreEntry, Int) -> Void)?
    public private(set) var revision: Int = 0

    public init(
        store: ScoreStore? = nil,
        observeCloudChanges: Bool = true,
        syncOnInit: Bool = true
    ) {
        self.store = store ?? ScoreStore(syncOnInit: syncOnInit)
        if syncOnInit {
            pushWidgetSnapshot()
        }

        if observeCloudChanges {
            syncObserver = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: NSUbiquitousKeyValueStore.default,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshFromCloud()
                }
            }
        }
    }

    public func refreshFromCloud() {
        if store.syncFromCloud() {
            revision += 1
            pushWidgetSnapshot()
        }
    }

    public func record(_ entry: ScoreEntry) {
        store.record(entry)
        revision += 1
        pushWidgetSnapshot()
        onScoreRecorded?(entry, store.currentDailyStreak())
    }

    public func topScores(for difficulty: Difficulty, limit: Int = 10) -> [ScoreEntry] {
        _ = revision
        return store.topScores(for: difficulty, limit: limit)
    }

    public func bestTime(for difficulty: Difficulty) -> Int? {
        _ = revision
        return store.bestTime(for: difficulty)
    }

    public func highScore(for difficulty: Difficulty) -> Int? {
        _ = revision
        return store.highScore(for: difficulty)
    }

    public func isDailyCompleted(for key: String) -> Bool {
        _ = revision
        return store.isDailyCompleted(for: key)
    }

    public func currentDailyStreak(asOf date: Date = Date()) -> Int {
        _ = revision
        return store.currentDailyStreak(asOf: date)
    }

    public func pushWidgetSnapshot() {
        WidgetSharedStore.save(
            completedDailyKeys: store.data.completedDailyKeys,
            currentStreak: store.currentDailyStreak()
        )
    }
}

@MainActor
@Observable
public final class SavedGameModel {
    private let store: SavedGameStore
    private var syncObserver: NSObjectProtocol?
    public private(set) var savedGame: SavedGameState?

    public init(
        store: SavedGameStore? = nil,
        observeCloudChanges: Bool = true,
        syncOnInit: Bool = true
    ) {
        let resolved = store ?? SavedGameStore(syncOnInit: syncOnInit)
        self.store = resolved
        self.savedGame = resolved.load()
        if observeCloudChanges {
            syncObserver = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: NSUbiquitousKeyValueStore.default,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshFromCloud()
                }
            }
        }
    }

    public func refreshFromCloud() {
        if store.syncFromCloud() {
            savedGame = store.load()
        }
    }

    public func save(_ state: SavedGameState) {
        store.save(state)
        savedGame = state
    }

    public func clear() {
        store.clear()
        savedGame = nil
    }
}

@MainActor
@Observable
public final class GameViewModel {
    public let difficulty: Difficulty
    public let dailyKey: String?
    public let maxMistakes = 3

    public private(set) var cells: [SudokuCell]
    public private(set) var remainingCounts: [Int: Int] = [:]
    public var selectedIndex: Int?
    public var isDraftMode: Bool = false
    public private(set) var lockedDigit: Int?
    public private(set) var activeHint: SudokuHint?
    public private(set) var isPaused: Bool = false
    public private(set) var isCompleted: Bool = false
    public private(set) var isGameOver: Bool = false
    public private(set) var recentlyClearedIndices: Set<Int> = []
    public private(set) var clearEvent: ClearCelebrationEvent?

    public private(set) var elapsedSeconds: Int = 0
    public private(set) var score: Int = 0
    public private(set) var combo: Int = 0
    public private(set) var mistakes: Int = 0
    public private(set) var completionBonus: Int = 0

    private let maxUndoDepth = 500
    private var undoStack: [UndoSnapshot] = []
    private var scoredCellIndices: Set<Int> = []
    private var hasUserInteracted: Bool = false
    private var timerTask: Task<Void, Never>?
    private var clearPulseTask: Task<Void, Never>?
    private var persistTask: Task<Void, Never>?
    private let scoresModel: ScoresModel?
    private let savedGameModel: SavedGameModel?
    public let settings: AppSettings?

    public var isActive: Bool { !isPaused && !isCompleted && !isGameOver }
    public var highlightMistakes: Bool { settings?.highlightMistakes ?? true }
    public var threeMistakeLimitEnabled: Bool { settings?.threeMistakeLimit ?? false }
    public var zenModeEnabled: Bool { settings?.zenMode ?? false }

    public var shareSummaryText: String {
        let header = dailyKey != nil
            ? String(localized: "Sudoku Daily · \(difficulty.title)")
            : String(localized: "Sudoku · \(difficulty.title)")
        let accuracy = mistakes == 0
            ? String(localized: "Clean solve")
            : (mistakes == 1
                ? String(localized: "1 mistake")
                : String(localized: "\(mistakes) mistakes"))
        let scoreText = String(localized: "\(score.formatted()) pts")
        return "\(header)\n⏱ \(TimeFormatter.mmss(elapsedSeconds)) · \(scoreText) · \(accuracy)"
    }
    public var canUndo: Bool { !undoStack.isEmpty && isActive }

    public var canErase: Bool {
        guard isActive,
              let idx = selectedIndex,
              cells.indices.contains(idx) else { return false }
        let cell = cells[idx]
        return !cell.isGiven && (cell.value != nil || !cell.notes.isEmpty)
    }

    public var filledPercentage: Double {
        let totalEditable = cells.filter { !$0.isGiven }.count
        guard totalEditable > 0 else { return 1.0 }
        let solvedEditable = cells.filter { !$0.isGiven && $0.value == $0.solution }.count
        return Double(solvedEditable) / Double(totalEditable)
    }

    public init(
        puzzle: GeneratedPuzzle,
        scoresModel: ScoresModel? = nil,
        savedGameModel: SavedGameModel? = nil,
        settings: AppSettings? = nil
    ) {
        self.difficulty = puzzle.difficulty
        self.dailyKey = puzzle.dailyKey
        self.cells = puzzle.makeCells()
        self.scoresModel = scoresModel
        self.savedGameModel = savedGameModel
        self.settings = settings
        self.hasUserInteracted = false
        recomputeRemainingCounts()
    }

    public init(
        savedState: SavedGameState,
        scoresModel: ScoresModel? = nil,
        savedGameModel: SavedGameModel? = nil,
        settings: AppSettings? = nil
    ) {
        self.difficulty = savedState.difficulty
        self.dailyKey = savedState.dailyKey
        self.cells = savedState.cells
        self.elapsedSeconds = savedState.elapsedSeconds
        self.score = savedState.score
        self.combo = savedState.combo
        self.mistakes = savedState.mistakes
        self.scoredCellIndices = savedState.scoredCellIndices
        self.scoresModel = scoresModel
        self.savedGameModel = savedGameModel
        self.settings = settings
        self.hasUserInteracted = true
        recomputeRemainingCounts()
    }

    public func startTimer() {
        guard timerTask == nil, isActive else { return }
        LiveActivityManager.start(
            difficultyTitle: difficulty.title,
            isDaily: dailyKey != nil,
            progressPercent: Int((filledPercentage * 100).rounded()),
            elapsedSeconds: elapsedSeconds
        )
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { break }
                if self.isActive {
                    self.elapsedSeconds += 1
                    if self.hasUserInteracted && self.elapsedSeconds % 5 == 0 {
                        self.persistProgress()
                    }
                }
            }
        }
    }

    public func stopTimer() {
        timerTask?.cancel()
        timerTask = nil
        if hasUserInteracted && !isCompleted && !isGameOver {
            persistProgressImmediately()
        }
        if isCompleted || isGameOver {
            LiveActivityManager.endAll()
        }
    }

    public func togglePause() {
        guard !isCompleted && !isGameOver else { return }
        setPaused(!isPaused)
        Haptics.toggleAction()
        SoundEffects.toggleAction()
    }

    public func setPaused(_ paused: Bool) {
        guard !isCompleted && !isGameOver else { return }
        guard isPaused != paused else { return }
        isPaused = paused
        LiveActivityManager.update(
            progressPercent: Int((filledPercentage * 100).rounded()),
            isPaused: paused,
            elapsedSeconds: elapsedSeconds
        )
        if paused {
            timerTask?.cancel()
            timerTask = nil
            if hasUserInteracted {
                persistProgressImmediately()
            }
        } else {
            startTimer()
        }
    }

    public func selectCell(_ index: Int) {
        guard (0..<81).contains(index), isActive else { return }
        if selectedIndex != index {
            selectedIndex = index
            if lockedDigit == nil {
                Haptics.selectCell()
            }
        }

        // Number-first (digit lock) mode: tapping an editable cell immediately applies the locked digit
        if let digit = lockedDigit, !cells[index].isGiven {
            inputDigit(digit)
        }
    }

    /// Keyboard arrow navigation for iPad / hardware keyboards.
    public func moveSelection(dRow: Int, dCol: Int) {
        guard isActive else { return }
        let current = selectedIndex ?? 40 // center cell if none selected
        let row = (current / 9 + dRow + 9) % 9
        let col = (current % 9 + dCol + 9) % 9
        selectedIndex = row * 9 + col
        Haptics.selectCell()
    }

    public func toggleDraftMode() {
        guard isActive else { return }
        isDraftMode.toggle()
        if !isDraftMode, let locked = lockedDigit, (remainingCounts[locked] ?? 0) == 0 {
            lockedDigit = nil
        }
        Haptics.toggleAction()
        SoundEffects.toggleAction()
    }

    /// Fills all empty cells with valid pencil-mark candidates (long-press Draft shortcut).
    public func fillAutoNotes() {
        guard isActive else { return }
        var rowMask = [UInt16](repeating: 0, count: 9)
        var colMask = [UInt16](repeating: 0, count: 9)
        var boxMask = [UInt16](repeating: 0, count: 9)

        for idx in 0..<81 {
            if let val = cells[idx].value, (1...9).contains(val) {
                let bit: UInt16 = 1 << val
                let r = idx / 9
                let c = idx % 9
                let b = (r / 3) * 3 + (c / 3)
                rowMask[r] |= bit
                colMask[c] |= bit
                boxMask[b] |= bit
            }
        }

        let fullMask: UInt16 = 0x3FE
        var updatedNotes: [Int: Set<Int>] = [:]
        for idx in 0..<81 where cells[idx].value == nil {
            let r = idx / 9
            let c = idx % 9
            let b = (r / 3) * 3 + (c / 3)
            var avail = fullMask & ~(rowMask[r] | colMask[c] | boxMask[b])
            var set = Set<Int>()
            while avail != 0 {
                let bit = avail & (~avail &+ 1)
                avail ^= bit
                set.insert(bit.trailingZeroBitCount)
            }
            if cells[idx].notes != set {
                updatedNotes[idx] = set
            }
        }

        guard !updatedNotes.isEmpty else { return }
        hasUserInteracted = true
        pushUndoSnapshot()
        for (idx, set) in updatedNotes {
            cells[idx].notes = set
        }
        Haptics.unitCleared(comboCount: 1, clearedAllOfDigit: false)
        SoundEffects.toggleAction()
        persistProgress()
    }

    /// Long-press a number key to lock/unlock Number-First input mode.
    public func toggleDigitLock(_ digit: Int) {
        guard (1...9).contains(digit), isActive else { return }
        if lockedDigit == digit {
            lockedDigit = nil
            Haptics.digitLock(locked: false)
        } else {
            let isExhausted = (remainingCounts[digit] ?? 0) == 0 && !isDraftMode
            guard !isExhausted else { return }
            lockedDigit = digit
            Haptics.digitLock(locked: true)
        }
        SoundEffects.toggleAction()
    }

    /// Tapping a digit key either unlocks it (if it was the locked digit) or enters it in the selected cell.
    public func tapDigitKey(_ digit: Int) {
        guard (1...9).contains(digit), isActive else { return }
        if lockedDigit == digit {
            lockedDigit = nil
            Haptics.digitLock(locked: false)
            SoundEffects.toggleAction()
            return
        }
        if lockedDigit != nil {
            let isExhausted = (remainingCounts[digit] ?? 0) == 0 && !isDraftMode
            guard !isExhausted else { return }
            lockedDigit = digit
            Haptics.digitLock(locked: true)
            SoundEffects.toggleAction()
            return
        }
        inputDigit(digit)
    }

    public func requestHint() {
        guard isActive else { return }
        guard let hint = HintEngine.findHint(in: cells) else { return }
        lockedDigit = nil
        selectedIndex = hint.cellIndex
        activeHint = hint
        Haptics.hintFound()
        SoundEffects.toggleAction()
    }

    public func applyActiveHint() {
        guard isActive, let hint = activeHint else { return }
        let previousDraft = isDraftMode
        isDraftMode = false
        selectedIndex = hint.cellIndex
        inputDigit(hint.digit)
        isDraftMode = previousDraft
        activeHint = nil
    }

    public func dismissHint() {
        activeHint = nil
    }

    public func inputDigit(_ digit: Int) {
        guard (1...9).contains(digit),
              let idx = selectedIndex,
              isActive else { return }

        let current = cells[idx]
        guard !current.isGiven else { return }

        if isDraftMode {
            guard current.value == nil else { return }
            hasUserInteracted = true
            pushUndoSnapshot()
            if cells[idx].notes.contains(digit) {
                cells[idx].notes.remove(digit)
            } else {
                cells[idx].notes.insert(digit)
            }
            Haptics.placeNote()
            SoundEffects.tapKey()
            persistProgress()
            return
        }

        if current.value == digit { return }

        hasUserInteracted = true
        pushUndoSnapshot()
        cells[idx].value = digit
        cells[idx].notes.removeAll()
        recomputeRemainingCounts()

        if activeHint?.cellIndex == idx {
            activeHint = nil
        }

        if digit == current.solution {
            if !scoredCellIndices.contains(idx) {
                scoredCellIndices.insert(idx)
                combo += 1
                score += ScoringSystem.pointsForCorrectPlacement(difficulty: difficulty, combo: combo)
            }
            if settings?.autoPruneNotes ?? true {
                for peer in SudokuEngine.peers(of: idx) {
                    cells[peer].notes.remove(digit)
                }
            }

            if lockedDigit == digit && (remainingCounts[digit] ?? 0) == 0 {
                lockedDigit = nil
            }

            if checkCompletion() {
                return
            }

            let clearResult = detectClears(at: idx, digit: digit)
            if !clearResult.indices.isEmpty {
                Haptics.unitCleared(
                    comboCount: clearResult.unitCount,
                    clearedAllOfDigit: clearResult.clearedDigit
                )
                SoundEffects.unitCleared(
                    comboCount: clearResult.unitCount,
                    clearedAllOfDigit: clearResult.clearedDigit
                )
                triggerClearPulse(
                    originIndex: idx,
                    indices: clearResult.indices,
                    unitCount: clearResult.unitCount,
                    clearedDigit: clearResult.clearedDigit
                )
            } else {
                Haptics.tapKey()
                SoundEffects.tapKey()
            }
            persistProgress()
        } else {
            combo = 0
            mistakes += 1
            score = max(0, score - ScoringSystem.penaltyForMistake(difficulty: difficulty))
            Haptics.mistake()
            SoundEffects.mistake()

            if threeMistakeLimitEnabled && mistakes >= maxMistakes {
                triggerGameOver()
                return
            }
            persistProgress()
        }
    }

    public func eraseSelected() {
        guard canErase, let idx = selectedIndex else { return }
        hasUserInteracted = true
        pushUndoSnapshot()
        cells[idx].value = nil
        cells[idx].notes.removeAll()
        recomputeRemainingCounts()
        if activeHint?.cellIndex == idx {
            activeHint = nil
        }
        Haptics.toggleAction()
        SoundEffects.toggleAction()
        persistProgress()
    }

    public func undo() {
        guard let snapshot = undoStack.popLast(), isActive else { return }
        cells = snapshot.cells
        score = snapshot.score
        combo = snapshot.combo
        mistakes = snapshot.mistakes
        scoredCellIndices = snapshot.scoredCellIndices
        recomputeRemainingCounts()
        activeHint = nil
        clearPulseTask?.cancel()
        clearPulseTask = nil
        recentlyClearedIndices = []
        Haptics.toggleAction()
        SoundEffects.toggleAction()
        persistProgress()
    }

    private func triggerGameOver() {
        isGameOver = true
        lockedDigit = nil
        activeHint = nil
        clearEvent = nil
        timerTask?.cancel()
        timerTask = nil
        persistTask?.cancel()
        persistTask = nil
        savedGameModel?.clear()
        LiveActivityManager.endAll()
        Haptics.gameOver()
    }

    private func recomputeRemainingCounts() {
        var counts = remainingCounts
        for digit in 1...9 {
            counts[digit] = 9
        }
        for idx in 0..<cells.count {
            let cell = cells[idx]
            if let val = cell.value, val == cell.solution {
                let current = counts[val] ?? 0
                counts[val] = current > 0 ? current - 1 : 0
            }
        }
        remainingCounts = counts
    }

    private func detectClears(at index: Int, digit: Int) -> (indices: Set<Int>, unitCount: Int, clearedDigit: Bool) {
        let row = index / 9
        let col = index % 9
        let boxRow = (row / 3) * 3
        let boxCol = (col / 3) * 3

        var clearedIndices = Set<Int>()
        var unitCount = 0

        let rowStart = row * 9
        var rowSolved = true
        for c in 0..<9 {
            let i = rowStart + c
            if cells[i].value != cells[i].solution {
                rowSolved = false
                break
            }
        }
        if rowSolved {
            for c in 0..<9 { clearedIndices.insert(rowStart + c) }
            unitCount += 1
        }

        var colSolved = true
        for r in 0..<9 {
            let i = r * 9 + col
            if cells[i].value != cells[i].solution {
                colSolved = false
                break
            }
        }
        if colSolved {
            for r in 0..<9 { clearedIndices.insert(r * 9 + col) }
            unitCount += 1
        }

        var boxSolved = true
        boxLoop: for dr in 0..<3 {
            let base = (boxRow + dr) * 9 + boxCol
            for dc in 0..<3 {
                let i = base + dc
                if cells[i].value != cells[i].solution {
                    boxSolved = false
                    break boxLoop
                }
            }
        }
        if boxSolved {
            for dr in 0..<3 {
                let base = (boxRow + dr) * 9 + boxCol
                for dc in 0..<3 { clearedIndices.insert(base + dc) }
            }
            unitCount += 1
        }

        var clearedDigit = true
        for i in 0..<81 where cells[i].solution == digit {
            if cells[i].value != digit {
                clearedDigit = false
                break
            }
        }
        if clearedDigit {
            for i in 0..<81 where cells[i].solution == digit {
                clearedIndices.insert(i)
            }
        }

        return (clearedIndices, unitCount, clearedDigit)
    }

    private func triggerClearPulse(originIndex: Int, indices: Set<Int>, unitCount: Int, clearedDigit: Bool) {
        clearPulseTask?.cancel()
        recentlyClearedIndices = indices
        clearEvent = ClearCelebrationEvent(
            originIndex: originIndex,
            indices: indices,
            unitCount: unitCount,
            clearedDigit: clearedDigit
        )
        clearPulseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(550))
            guard !Task.isCancelled else { return }
            self?.recentlyClearedIndices = []
        }
    }

    private func pushUndoSnapshot() {
        if undoStack.count >= maxUndoDepth {
            undoStack.removeFirst(undoStack.count - maxUndoDepth + 1)
        }
        undoStack.append(
            UndoSnapshot(
                cells: cells,
                score: score,
                combo: combo,
                mistakes: mistakes,
                scoredCellIndices: scoredCellIndices
            )
        )
    }

    private func persistProgress() {
        guard !isCompleted && !isGameOver, hasUserInteracted else { return }
        persistTask?.cancel()
        persistTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            self?.persistProgressImmediately()
        }
    }

    private func persistProgressImmediately() {
        persistTask?.cancel()
        persistTask = nil
        guard !isCompleted && !isGameOver, hasUserInteracted else { return }
        let state = SavedGameState(
            difficulty: difficulty,
            dailyKey: dailyKey,
            cells: cells,
            elapsedSeconds: elapsedSeconds,
            score: score,
            combo: combo,
            mistakes: mistakes,
            scoredCellIndices: scoredCellIndices
        )
        savedGameModel?.save(state)
    }

    @discardableResult
    private func checkCompletion() -> Bool {
        let solved = cells.allSatisfy { $0.value == $0.solution }
        guard solved else { return false }

        isCompleted = true
        lockedDigit = nil
        activeHint = nil
        clearEvent = nil
        timerTask?.cancel()
        timerTask = nil
        clearPulseTask?.cancel()
        clearPulseTask = nil
        persistTask?.cancel()
        persistTask = nil
        savedGameModel?.clear()
        LiveActivityManager.endAll()
        Haptics.puzzleComplete()
        SoundEffects.puzzleComplete()

        let bonus = ScoringSystem.completionTimeBonus(
            difficulty: difficulty,
            elapsedSeconds: elapsedSeconds,
            mistakes: mistakes
        )
        completionBonus = bonus
        score += bonus

        let entry = ScoreEntry(
            difficulty: difficulty,
            score: score,
            elapsedSeconds: elapsedSeconds,
            mistakes: mistakes,
            date: Date(),
            dailyKey: dailyKey
        )
        scoresModel?.record(entry)
        return true
    }
}
