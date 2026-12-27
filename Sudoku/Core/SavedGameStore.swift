import Foundation

public struct SavedGameState: Codable, Equatable, Sendable {
    public let difficulty: Difficulty
    public let dailyKey: String?
    public let cells: [SudokuCell]
    public let elapsedSeconds: Int
    public let score: Int
    public let combo: Int
    public let mistakes: Int
    public let scoredCellIndices: Set<Int>
    public let savedAt: Date

    public var filledPercentage: Double {
        let totalEditable = cells.filter { !$0.isGiven }.count
        guard totalEditable > 0 else { return 1.0 }
        let solvedEditable = cells.filter { !$0.isGiven && $0.value == $0.solution }.count
        return Double(solvedEditable) / Double(totalEditable)
    }

    public init(
        difficulty: Difficulty,
        dailyKey: String?,
        cells: [SudokuCell],
        elapsedSeconds: Int,
        score: Int,
        combo: Int,
        mistakes: Int,
        scoredCellIndices: Set<Int>,
        savedAt: Date = Date()
    ) {
        self.difficulty = difficulty
        self.dailyKey = dailyKey
        self.cells = cells
        self.elapsedSeconds = elapsedSeconds
        self.score = score
        self.combo = combo
        self.mistakes = mistakes
        self.scoredCellIndices = scoredCellIndices
        self.savedAt = savedAt
    }
}

/// Envelope with a modification timestamp so clearing a finished game on one device
/// cleanly clears stale in-progress games on other devices (tombstone semantics).
private struct SavedGameEnvelope: Codable, Equatable {
    let state: SavedGameState?
    let updatedAt: Date
}

/// Persists a single in-progress game locally and syncs it across devices via iCloud Key-Value Store.
public final class SavedGameStore {
    private let defaults: UserDefaults
    private let cloudStore: CloudKeyValueStore?
    private let storageKey: String

    public init(
        defaults: UserDefaults = .standard,
        cloudStore: CloudKeyValueStore? = SystemCloudKeyValueStore(),
        storageKey: String = "com.sudoku.savedGame.v1",
        syncOnInit: Bool = true
    ) {
        self.defaults = defaults
        self.cloudStore = cloudStore
        self.storageKey = storageKey
        if syncOnInit {
            _ = syncFromCloud()
        }
    }

    public func load() -> SavedGameState? {
        guard let envelope = decodeEnvelope(from: defaults.data(forKey: storageKey)),
              let state = envelope.state else {
            return nil
        }

        guard isValidInProgress(state) else {
            clear()
            return nil
        }
        return state
    }

    public func save(_ state: SavedGameState) {
        let envelope = SavedGameEnvelope(state: state, updatedAt: state.savedAt)
        persist(envelope)
    }

    public func clear(at date: Date = Date()) {
        let tombstone = SavedGameEnvelope(state: nil, updatedAt: date)
        persist(tombstone)
        cloudStore?.synchronize()
    }

    /// Reconciles local and iCloud saved game state using last-write-wins timestamps.
    /// Returns `true` if local state changed.
    @discardableResult
    public func syncFromCloud() -> Bool {
        guard let cloudStore else { return false }
        cloudStore.synchronize()

        let local = decodeEnvelope(from: defaults.data(forKey: storageKey))
        let remote = decodeEnvelope(from: cloudStore.data(forKey: storageKey))

        switch (local, remote) {
        case (_, nil):
            if let local, let encoded = try? JSONEncoder().encode(local) {
                cloudStore.set(encoded, forKey: storageKey)
                cloudStore.synchronize()
            }
            return false

        case (nil, let r?):
            if let state = r.state, !isValidInProgress(state) {
                return false
            }
            if let encoded = try? JSONEncoder().encode(r) {
                defaults.set(encoded, forKey: storageKey)
            }
            return r.state != nil

        case (let l?, let r?):
            if r.updatedAt > l.updatedAt {
                if let state = r.state, !isValidInProgress(state) {
                    return false
                }
                if let encoded = try? JSONEncoder().encode(r) {
                    defaults.set(encoded, forKey: storageKey)
                }
                return r.state != l.state
            } else if l.updatedAt > r.updatedAt {
                if let encoded = try? JSONEncoder().encode(l) {
                    cloudStore.set(encoded, forKey: storageKey)
                    cloudStore.synchronize()
                }
                return false
            }
            return false
        }
    }

    private func persist(_ envelope: SavedGameEnvelope) {
        guard let encoded = try? JSONEncoder().encode(envelope) else { return }
        defaults.set(encoded, forKey: storageKey)
        cloudStore?.set(encoded, forKey: storageKey)
    }

    private func decodeEnvelope(from data: Data?) -> SavedGameEnvelope? {
        guard let data else { return nil }
        if let envelope = try? JSONDecoder().decode(SavedGameEnvelope.self, from: data) {
            return envelope
        }
        // Backward compatibility with pre-sync SavedGameState payloads
        if let legacy = try? JSONDecoder().decode(SavedGameState.self, from: data) {
            return SavedGameEnvelope(state: legacy, updatedAt: legacy.savedAt)
        }
        return nil
    }

    private func isValidInProgress(_ state: SavedGameState) -> Bool {
        guard state.cells.count == 81,
              state.elapsedSeconds >= 0,
              state.score >= 0,
              state.mistakes >= 0,
              state.combo >= 0 else {
            return false
        }
        let isValidStructure = state.cells.enumerated().allSatisfy { offset, cell in
            guard cell.index == offset, (1...9).contains(cell.solution) else { return false }
            if let value = cell.value {
                guard (1...9).contains(value), cell.notes.isEmpty else { return false }
                if cell.isGiven && value != cell.solution { return false }
            } else {
                if cell.isGiven { return false }
                guard cell.notes.allSatisfy({ (1...9).contains($0) }) else { return false }
            }
            return true
        }
        let isAlreadySolved = state.cells.allSatisfy { $0.value == $0.solution }
        let hasValidSolution = SudokuEngine.isValidCompleteBoard(state.cells.map(\.solution))
        let hasValidScoredIndices = state.scoredCellIndices.allSatisfy { idx in
            (0..<81).contains(idx) && !state.cells[idx].isGiven
        }
        return isValidStructure && hasValidSolution && hasValidScoredIndices && !isAlreadySolved
    }
}
