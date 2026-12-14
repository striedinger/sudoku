import Foundation

public struct SudokuHint: Equatable, Sendable {
    public let cellIndex: Int
    public let digit: Int
    public let title: String
    public let explanation: String
    public let isCorrection: Bool

    public init(
        cellIndex: Int,
        digit: Int,
        title: String,
        explanation: String,
        isCorrection: Bool = false
    ) {
        self.cellIndex = cellIndex
        self.digit = digit
        self.title = title
        self.explanation = explanation
        self.isCorrection = isCorrection
    }
}

/// Finds a human-explainable next logical move (correction, naked single,
/// hidden single in box/row/column, or minimum-candidate fallback).
public enum HintEngine {
    public static func findHint(in cells: [SudokuCell]) -> SudokuHint? {
        guard cells.count == 81 else { return nil }

        // 1. Flag any existing mistake first
        if let wrong = cells.first(where: { $0.isConflict }) {
            return SudokuHint(
                cellIndex: wrong.index,
                digit: wrong.solution,
                title: "Check This Cell",
                explanation: "This entry conflicts with the board. Replace it with \(wrong.solution).",
                isCorrection: true
            )
        }

        // Compute valid candidates for each empty cell using current board state
        var candidates = Array(repeating: Set<Int>(), count: 81)
        var emptyIndices: [Int] = []

        for idx in 0..<81 where cells[idx].value == nil {
            emptyIndices.append(idx)
            var used = Set<Int>()
            for peer in SudokuEngine.peers(of: idx) {
                if let val = cells[peer].value {
                    used.insert(val)
                }
            }
            candidates[idx] = Set(1...9).subtracting(used)
        }

        guard !emptyIndices.isEmpty else { return nil }

        // 2. Naked Single: cell with only 1 possible digit
        if let idx = emptyIndices.first(where: { candidates[$0].count == 1 }),
           let digit = candidates[idx].first {
            return SudokuHint(
                cellIndex: idx,
                digit: digit,
                title: "Only Candidate",
                explanation: "Only \(digit) can go here—every other digit appears in its row, column, or box."
            )
        }

        // 3. Hidden Single in a 3x3 box
        for box in 0..<9 {
            let boxRow = (box / 3) * 3
            let boxCol = (box % 3) * 3
            var boxCells: [Int] = []
            for r in boxRow..<(boxRow + 3) {
                for c in boxCol..<(boxCol + 3) {
                    let idx = r * 9 + c
                    if cells[idx].value == nil {
                        boxCells.append(idx)
                    }
                }
            }
            for digit in 1...9 {
                let spots = boxCells.filter { candidates[$0].contains(digit) }
                if spots.count == 1, let idx = spots.first {
                    return SudokuHint(
                        cellIndex: idx,
                        digit: digit,
                        title: "Hidden Single",
                        explanation: "This is the only spot for \(digit) in this 3×3 box."
                    )
                }
            }
        }

        // 4. Hidden Single in a row
        for row in 0..<9 {
            let rowCells = (0..<9).map { row * 9 + $0 }.filter { cells[$0].value == nil }
            for digit in 1...9 {
                let spots = rowCells.filter { candidates[$0].contains(digit) }
                if spots.count == 1, let idx = spots.first {
                    return SudokuHint(
                        cellIndex: idx,
                        digit: digit,
                        title: "Hidden Single",
                        explanation: "This is the only spot for \(digit) in row \(row + 1)."
                    )
                }
            }
        }

        // 5. Hidden Single in a column
        for col in 0..<9 {
            let colCells = (0..<9).map { $0 * 9 + col }.filter { cells[$0].value == nil }
            for digit in 1...9 {
                let spots = colCells.filter { candidates[$0].contains(digit) }
                if spots.count == 1, let idx = spots.first {
                    return SudokuHint(
                        cellIndex: idx,
                        digit: digit,
                        title: "Hidden Single",
                        explanation: "This is the only spot for \(digit) in column \(col + 1)."
                    )
                }
            }
        }

        // 6. Fallback: pick empty cell with fewest remaining candidates
        if let bestIdx = emptyIndices.min(by: { candidates[$0].count < candidates[$1].count }) {
            let digit = cells[bestIdx].solution
            return SudokuHint(
                cellIndex: bestIdx,
                digit: digit,
                title: "Next Best Move",
                explanation: "Place \(digit) here to unlock the surrounding cells."
            )
        }

        return nil
    }
}
