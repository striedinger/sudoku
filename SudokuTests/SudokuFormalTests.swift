import XCTest
@testable import Sudoku

private final class InMemoryCloudStore: CloudKeyValueStore, @unchecked Sendable {
    var storage: [String: Data] = [:]
    func data(forKey key: String) -> Data? { storage[key] }
    func set(_ data: Data?, forKey key: String) { storage[key] = data }
    @discardableResult func synchronize() -> Bool { true }
}

final class SudokuFormalTests: XCTestCase {

    // MARK: - 1. SudokuEngine Validity, Uniqueness & Determinism

    func testEngineGeneratesValidUniquePuzzles() {
        for diff in Difficulty.allCases {
            for i in 0..<15 {
                let seed = UInt64(diff.hashValue & 0xFFFF) * 10_000 + UInt64(i + 1)
                let puzzle = SudokuEngine.generate(difficulty: diff, seed: seed)

                XCTAssertTrue(SudokuEngine.isValidCompleteBoard(puzzle.solution))
                for idx in 0..<81 {
                    XCTAssertTrue(puzzle.givens[idx] == 0 || puzzle.givens[idx] == puzzle.solution[idx])
                }
                XCTAssertEqual(SudokuEngine.countSolutions(puzzle.givens, limit: 2), 1)
            }
        }
    }

    func testEngineTotalityOnMalformedInputs() {
        XCTAssertEqual(SudokuEngine.countSolutions([], limit: 2), 0)
        XCTAssertEqual(SudokuEngine.countSolutions(Array(repeating: 99, count: 81), limit: 2), 0)
        XCTAssertEqual(SudokuEngine.countSolutions(Array(repeating: 1, count: 81), limit: 2), 0)
        XCTAssertTrue(SudokuEngine.peers(of: -1).isEmpty)
        XCTAssertTrue(SudokuEngine.peers(of: 81).isEmpty)
        for i in 0..<81 {
            let peers = SudokuEngine.peers(of: i)
            XCTAssertEqual(peers.count, 20)
            XCTAssertFalse(peers.contains(i))
        }
    }

    func testDailyPuzzleDeterminism() {
        let cal = Calendar(identifier: .gregorian)
        let baseDate = cal.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        for d in 0..<14 {
            let date = cal.date(byAdding: .day, value: d, to: baseDate)!
            let a = SudokuEngine.generateDaily(for: date, calendar: cal)
            let b = SudokuEngine.generateDaily(for: date, calendar: cal)
            XCTAssertEqual(a.givens, b.givens)
            XCTAssertEqual(a.solution, b.solution)
            XCTAssertEqual(a.dailyKey, b.dailyKey)
        }
    }

    // MARK: - 2. HintEngine Soundness & Convergence

    func testHintEngineSoundnessAndConvergence() {
        for i in 0..<6 {
            let diff = Difficulty.allCases[i % 3]
            let puzzle = SudokuEngine.generate(difficulty: diff, seed: UInt64(9000 + i))
            var cells = puzzle.makeCells()

            if let firstEmpty = cells.firstIndex(where: { !$0.isGiven }) {
                cells[firstEmpty].value = (cells[firstEmpty].solution % 9) + 1
                let conflictHint = HintEngine.findHint(in: cells)
                XCTAssertNotNil(conflictHint)
                XCTAssertTrue(conflictHint?.isCorrection == true)
                XCTAssertEqual(conflictHint?.cellIndex, firstEmpty)
                XCTAssertEqual(conflictHint?.digit, cells[firstEmpty].solution)
                cells[firstEmpty].value = conflictHint?.digit
            }

            while cells.contains(where: { $0.value == nil }) {
                let hint = HintEngine.findHint(in: cells)
                XCTAssertNotNil(hint)
                guard let hint else { break }
                XCTAssertFalse(cells[hint.cellIndex].isGiven)
                XCTAssertEqual(hint.digit, cells[hint.cellIndex].solution)
                XCTAssertFalse(hint.isCorrection)
                cells[hint.cellIndex].value = hint.digit
            }

            XCTAssertNil(HintEngine.findHint(in: cells))
            XCTAssertTrue(SudokuEngine.isValidCompleteBoard(cells.compactMap(\.value)))
        }
    }

    // MARK: - 3. GameViewModel State-Machine, Auto-Notes, Zen Mode & Anti-Farming

    @MainActor
    func testGameViewModelInvariantsAndAutoNotes() {
        let puzzle = SudokuEngine.generate(difficulty: .medium, seed: 2026)
        let defaults = UserDefaults(suiteName: "test.vm.\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults, cloudStore: nil, observeCloudChanges: false, syncOnInit: false)
        settings.zenMode = true
        let vm = GameViewModel(puzzle: puzzle, settings: settings)

        XCTAssertTrue(vm.zenModeEnabled)

        // Auto-Notes fills valid candidates on all empty cells and can be undone cleanly
        vm.fillAutoNotes()
        let emptyCells = vm.cells.filter { $0.value == nil }
        XCTAssertTrue(emptyCells.allSatisfy { !$0.notes.isEmpty && $0.notes.contains($0.solution) })
        XCTAssertTrue(vm.canUndo)
        vm.undo()
        XCTAssertTrue(vm.cells.allSatisfy { $0.notes.isEmpty })

        // Anti-farming: erasing or undoing a scored cell never grants duplicate points
        let target = vm.cells.firstIndex(where: { !$0.isGiven })!
        let correct = vm.cells[target].solution
        vm.selectCell(target)
        vm.inputDigit(correct)
        let scoreAfterFirst = vm.score
        vm.eraseSelected()
        vm.inputDigit(correct)
        XCTAssertEqual(vm.score, scoreAfterFirst)
        vm.undo()
        vm.inputDigit(correct)
        XCTAssertEqual(vm.score, scoreAfterFirst)
    }

    @MainActor
    func testGameViewModelStateMachineRandomizedTransitions() {
        var rng = SeededRNG(seed: 0xCAFEBABE)
        let puzzle = SudokuEngine.generate(difficulty: .easy, seed: 777)
        let defaults = UserDefaults(suiteName: "test.sm.\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults, cloudStore: nil, observeCloudChanges: false, syncOnInit: false)
        settings.threeMistakeLimit = true
        let vm = GameViewModel(puzzle: puzzle, settings: settings)

        for _ in 0..<1_000 {
            let wasTerminal = vm.isCompleted || vm.isGameOver
            let prevCells = vm.cells
            let prevScore = vm.score

            switch Int(rng.next() % 13) {
            case 0: vm.selectCell(Int(rng.next() % 81))
            case 1: vm.inputDigit(Int(rng.next() % 9) + 1)
            case 2: vm.tapDigitKey(Int(rng.next() % 9) + 1)
            case 3: vm.toggleDigitLock(Int(rng.next() % 9) + 1)
            case 4: vm.toggleDraftMode()
            case 5: vm.eraseSelected()
            case 6: vm.undo()
            case 7: vm.requestHint()
            case 8: vm.applyActiveHint()
            case 9: vm.dismissHint()
            case 10: vm.fillAutoNotes()
            case 11: vm.moveSelection(dRow: Int(rng.next() % 3) - 1, dCol: Int(rng.next() % 3) - 1)
            default: vm.togglePause()
            }

            XCTAssertFalse(vm.isCompleted && vm.isGameOver)
            XCTAssertGreaterThanOrEqual(vm.score, 0)
            XCTAssertGreaterThanOrEqual(vm.mistakes, 0)
            if wasTerminal {
                XCTAssertEqual(vm.cells, prevCells)
                XCTAssertEqual(vm.score, prevScore)
                XCTAssertNil(vm.lockedDigit)
                XCTAssertNil(vm.activeHint)
            }
            for i in 0..<81 {
                if vm.cells[i].isGiven {
                    XCTAssertEqual(vm.cells[i].value, puzzle.givens[i])
                    XCTAssertTrue(vm.cells[i].notes.isEmpty)
                }
                if vm.cells[i].value != nil {
                    XCTAssertTrue(vm.cells[i].notes.isEmpty)
                }
            }
        }
    }

    // MARK: - 4. ScoreStore CRDT Semilattice Laws & SavedGameStore Validation

    func testScoreStoreCRDTLaws() {
        func makeEntry(_ offset: TimeInterval) -> ScoreEntry {
            ScoreEntry(difficulty: .medium, score: 1000, elapsedSeconds: 120, mistakes: 0, date: Date(timeIntervalSince1970: 1_700_000_000 + offset))
        }
        let setA = (0..<15).map { makeEntry(Double($0)) }
        let setB = (10..<25).map { makeEntry(Double($0)) }
        let setC = (18..<32).map { makeEntry(Double($0)) }

        func mergePair(_ left: [ScoreEntry], _ right: [ScoreEntry]) -> [ScoreEntry] {
            let cloud = InMemoryCloudStore()
            let s1 = ScoreStore(defaults: UserDefaults(suiteName: "test.crdt.\(UUID().uuidString)")!, cloudStore: cloud, syncOnInit: false)
            for e in left { s1.record(e) }
            let s2 = ScoreStore(defaults: UserDefaults(suiteName: "test.crdt.\(UUID().uuidString)")!, cloudStore: cloud, syncOnInit: false)
            for e in right { s2.record(e) }
            s1.syncFromCloud()
            return s1.data.entries
        }

        let ab = mergePair(setA, setB)
        let ba = mergePair(setB, setA)
        let aa = mergePair(setA, setA)
        let ab_c = mergePair(ab, setC)
        let a_bc = mergePair(setA, mergePair(setB, setC))

        XCTAssertEqual(aa, mergePair(setA, []))
        XCTAssertEqual(ab, ba)
        XCTAssertEqual(ab_c, a_bc)
    }

    func testSavedGameStoreRejectsCorruptedState() {
        let store = SavedGameStore(defaults: UserDefaults(suiteName: "test.bad.\(UUID().uuidString)")!, cloudStore: nil, syncOnInit: false)
        let badCells = (0..<81).map { SudokuCell(index: $0, value: 99, solution: 1, isGiven: false) }
        store.save(SavedGameState(difficulty: .easy, dailyKey: nil, cells: badCells, elapsedSeconds: -5, score: -10, combo: 0, mistakes: 0, scoredCellIndices: []))
        XCTAssertNil(store.load())

        // Also reject syntactically valid 1...9 digits that do not form a valid Sudoku solution
        let invalidSolutionCells = (0..<81).map { SudokuCell(index: $0, value: $0 == 0 ? nil : 1, solution: 1, isGiven: false) }
        store.save(SavedGameState(difficulty: .easy, dailyKey: nil, cells: invalidSolutionCells, elapsedSeconds: 5, score: 0, combo: 0, mistakes: 0, scoredCellIndices: []))
        XCTAssertNil(store.load())
    }

    func testCountSolutionsExactnessOnHardAndUnsolvableBoards() {
        let inkala = [
            8,0,0, 0,0,0, 0,0,0,
            0,0,3, 6,0,0, 0,0,0,
            0,7,0, 0,9,0, 2,0,0,
            0,5,0, 0,0,7, 0,0,0,
            0,0,0, 0,4,5, 7,0,0,
            0,0,0, 1,0,0, 0,3,0,
            0,0,1, 0,0,0, 0,6,8,
            0,0,8, 5,0,0, 0,1,0,
            0,9,0, 0,0,0, 4,0,0
        ]
        XCTAssertEqual(SudokuEngine.countSolutions(inkala, limit: 2), 1)

        var unsolvable = inkala
        unsolvable[1] = 2
        XCTAssertEqual(SudokuEngine.countSolutions(unsolvable, limit: 1), 0)
    }
}
