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
/// hidden single in box/row/column, or minimum-candidate fallback) using
/// zero-allocation stack bitmask deduction.
public enum HintEngine {
    private static let fullMask: UInt16 = 0x3FE // bits 1...9

    public static func findHint(in cells: [SudokuCell]) -> SudokuHint? {
        guard cells.count == 81 else { return nil }

        // 1. Flag any existing mistake first so every remaining deduction is provably sound.
        if let wrong = cells.first(where: { $0.isConflict }) {
            guard (1...9).contains(wrong.solution) else { return nil }
            return SudokuHint(
                cellIndex: wrong.index,
                digit: wrong.solution,
                title: String(localized: "Check This Cell"),
                explanation: String(localized: "This entry conflicts with the board. Replace it with \(wrong.solution)."),
                isCorrection: true
            )
        }

        // Stack-allocated bitmasks: 9 row + 9 col + 9 box + 81 candidate masks = 108 UInt16s (216 bytes).
        return withUnsafeTemporaryAllocation(of: UInt16.self, capacity: 108) { buf in
            buf.initialize(repeating: 0)
            let rowMask = buf.baseAddress!
            let colMask = rowMask.advanced(by: 9)
            let boxMask = rowMask.advanced(by: 18)
            let candidateMasks = rowMask.advanced(by: 27)

            var hasEmpty = false

            for idx in 0..<81 {
                if let val = cells[idx].value, (1...9).contains(val) {
                    let bit: UInt16 = 1 << val
                    let r = idx / 9
                    let c = idx % 9
                    let b = (r / 3) * 3 + (c / 3)
                    rowMask[r] |= bit
                    colMask[c] |= bit
                    boxMask[b] |= bit
                } else {
                    hasEmpty = true
                }
            }
            guard hasEmpty else { return nil }

            // Compute candidate bitmask for each empty cell; simultaneously check for Naked Singles.
            var bestFallbackIdx = -1
            var bestFallbackCount = 10

            for idx in 0..<81 where cells[idx].value == nil {
                let r = idx / 9
                let c = idx % 9
                let b = (r / 3) * 3 + (c / 3)
                let mask = fullMask & ~(rowMask[r] | colMask[c] | boxMask[b])
                candidateMasks[idx] = mask
                let count = mask.nonzeroBitCount

                // 2. Naked Single: cell with only 1 possible digit
                if count == 1 {
                    let digit = mask.trailingZeroBitCount
                    return SudokuHint(
                        cellIndex: idx,
                        digit: digit,
                        title: String(localized: "Only Candidate"),
                        explanation: String(localized: "Only \(digit) can go here—every other digit appears in its row, column, or box.")
                    )
                }

                if count > 0 && count < bestFallbackCount {
                    bestFallbackCount = count
                    bestFallbackIdx = idx
                }
            }

            // 3. Hidden Single in a 3x3 box using O(9) bitwise `once & ~twice` accumulation.
            for box in 0..<9 {
                let boxRow = (box / 3) * 3
                let boxCol = (box % 3) * 3
                var once: UInt16 = 0
                var twice: UInt16 = 0
                for dr in 0..<3 {
                    let rowBase = (boxRow + dr) * 9 + boxCol
                    for dc in 0..<3 {
                        let m = candidateMasks[rowBase + dc]
                        twice |= (once & m)
                        once |= m
                    }
                }
                let unique = once & ~twice
                if unique != 0 {
                    let digit = unique.trailingZeroBitCount
                    let bit: UInt16 = 1 << digit
                    for dr in 0..<3 {
                        let rowBase = (boxRow + dr) * 9 + boxCol
                        for dc in 0..<3 {
                            let idx = rowBase + dc
                            if (candidateMasks[idx] & bit) != 0 {
                                return SudokuHint(
                                    cellIndex: idx,
                                    digit: digit,
                                    title: String(localized: "Hidden Single"),
                                    explanation: String(localized: "This is the only spot for \(digit) in this 3×3 box.")
                                )
                            }
                        }
                    }
                }
            }

            // 4. Hidden Single in a row using O(9) bitwise `once & ~twice` accumulation.
            for row in 0..<9 {
                let rowStart = row * 9
                var once: UInt16 = 0
                var twice: UInt16 = 0
                for col in 0..<9 {
                    let m = candidateMasks[rowStart + col]
                    twice |= (once & m)
                    once |= m
                }
                let unique = once & ~twice
                if unique != 0 {
                    let digit = unique.trailingZeroBitCount
                    let bit: UInt16 = 1 << digit
                    for col in 0..<9 {
                        let idx = rowStart + col
                        if (candidateMasks[idx] & bit) != 0 {
                            return SudokuHint(
                                cellIndex: idx,
                                digit: digit,
                                title: String(localized: "Hidden Single"),
                                explanation: String(localized: "This is the only spot for \(digit) in row \(row + 1).")
                            )
                        }
                    }
                }
            }

            // 5. Hidden Single in a column using O(9) bitwise `once & ~twice` accumulation.
            for col in 0..<9 {
                var once: UInt16 = 0
                var twice: UInt16 = 0
                for row in 0..<9 {
                    let m = candidateMasks[row * 9 + col]
                    twice |= (once & m)
                    once |= m
                }
                let unique = once & ~twice
                if unique != 0 {
                    let digit = unique.trailingZeroBitCount
                    let bit: UInt16 = 1 << digit
                    for row in 0..<9 {
                        let idx = row * 9 + col
                        if (candidateMasks[idx] & bit) != 0 {
                            return SudokuHint(
                                cellIndex: idx,
                                digit: digit,
                                title: String(localized: "Hidden Single"),
                                explanation: String(localized: "This is the only spot for \(digit) in column \(col + 1).")
                            )
                        }
                    }
                }
            }

            // 6. Fallback: pick empty cell with fewest remaining candidates
            if bestFallbackIdx >= 0 {
                let digit = cells[bestFallbackIdx].solution
                guard (1...9).contains(digit) else { return nil }
                return SudokuHint(
                    cellIndex: bestFallbackIdx,
                    digit: digit,
                    title: String(localized: "Next Best Move"),
                    explanation: String(localized: "Place \(digit) here to unlock the surrounding cells.")
                )
            }

            return nil
        }
    }
}
