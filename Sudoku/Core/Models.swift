import Foundation

public enum Difficulty: String, CaseIterable, Identifiable, Codable, Sendable {
    case easy
    case medium
    case hard

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .easy: return String(localized: "Easy")
        case .medium: return String(localized: "Medium")
        case .hard: return String(localized: "Hard")
        }
    }

    /// Number of empty cells to dig while preserving a unique solution.
    public var targetHoles: Int {
        switch self {
        case .easy: return 36
        case .medium: return 46
        case .hard: return 54
        }
    }

    /// Base points awarded for each correct placement.
    public var basePointsPerCell: Int {
        switch self {
        case .easy: return 25
        case .medium: return 40
        case .hard: return 60
        }
    }

    /// Target completion time in seconds for full speed bonus.
    public var targetTimeSeconds: Int {
        switch self {
        case .easy: return 300
        case .medium: return 600
        case .hard: return 900
        }
    }
}

public struct SudokuCell: Equatable, Codable, Sendable {
    public let index: Int
    public var value: Int?
    public let solution: Int
    public let isGiven: Bool
    public var notes: Set<Int>

    public var row: Int { index / 9 }
    public var col: Int { index % 9 }
    public var box: Int { (row / 3) * 3 + (col / 3) }

    public var isConflict: Bool {
        guard let value else { return false }
        return !isGiven && value != solution
    }

    public init(
        index: Int,
        value: Int?,
        solution: Int,
        isGiven: Bool,
        notes: Set<Int> = []
    ) {
        self.index = index
        self.value = value
        self.solution = solution
        self.isGiven = isGiven
        self.notes = notes
    }
}

public struct GeneratedPuzzle: Equatable, Codable, Sendable {
    public let difficulty: Difficulty
    public let givens: [Int]       // 81 entries, 0 = empty
    public let solution: [Int]     // 81 entries, 1...9
    public let dailyKey: String?   // "YYYY-MM-DD" if Puzzle of the Day

    public init(difficulty: Difficulty, givens: [Int], solution: [Int], dailyKey: String? = nil) {
        self.difficulty = difficulty
        self.givens = givens
        self.solution = solution
        self.dailyKey = dailyKey
    }

    public func makeCells() -> [SudokuCell] {
        (0..<81).map { idx in
            let given = givens[idx]
            return SudokuCell(
                index: idx,
                value: given == 0 ? nil : given,
                solution: solution[idx],
                isGiven: given != 0
            )
        }
    }
}

public struct UndoSnapshot: Equatable, Sendable {
    public let cells: [SudokuCell]
    public let score: Int
    public let combo: Int
    public let mistakes: Int
    public let scoredCellIndices: Set<Int>

    public init(
        cells: [SudokuCell],
        score: Int,
        combo: Int,
        mistakes: Int,
        scoredCellIndices: Set<Int>
    ) {
        self.cells = cells
        self.score = score
        self.combo = combo
        self.mistakes = mistakes
        self.scoredCellIndices = scoredCellIndices
    }
}

public struct ScoreEntry: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let difficulty: Difficulty
    public let score: Int
    public let elapsedSeconds: Int
    public let mistakes: Int
    public let date: Date
    public let dailyKey: String?

    public init(
        id: UUID = UUID(),
        difficulty: Difficulty,
        score: Int,
        elapsedSeconds: Int,
        mistakes: Int,
        date: Date = Date(),
        dailyKey: String? = nil
    ) {
        self.id = id
        self.difficulty = difficulty
        self.score = score
        self.elapsedSeconds = elapsedSeconds
        self.mistakes = mistakes
        self.date = date
        self.dailyKey = dailyKey
    }
}

public struct DailyChallengeInfo: Equatable, Sendable {
    public let date: Date
    public let key: String
    public let difficulty: Difficulty
    public let dayNumber: Int

    public init(date: Date, key: String, difficulty: Difficulty, dayNumber: Int) {
        self.date = date
        self.key = key
        self.difficulty = difficulty
        self.dayNumber = dayNumber
    }
}

public enum TimeFormatter {
    public static func mmss(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public static func compact(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }
}
