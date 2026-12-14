import Foundation

public enum SudokuEngine {
    /// Generates a valid, uniquely solvable 9x9 Sudoku puzzle for the given difficulty.
    public static func generate(
        difficulty: Difficulty,
        seed: UInt64? = nil,
        dailyKey: String? = nil
    ) -> GeneratedPuzzle {
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        let solution = generateCompleteBoard(using: &rng)
        var puzzle = solution

        var indices = Array(0..<81)
        indices.shuffle(using: &rng)

        var removed = 0
        let targetHoles = difficulty.targetHoles

        for idx in indices {
            if removed >= targetHoles { break }
            let backup = puzzle[idx]
            puzzle[idx] = 0

            if countSolutions(puzzle, limit: 2) == 1 {
                removed += 1
            } else {
                puzzle[idx] = backup
            }
        }

        return GeneratedPuzzle(
            difficulty: difficulty,
            givens: puzzle,
            solution: solution,
            dailyKey: dailyKey
        )
    }

    /// Returns metadata for the Puzzle of the Day for a given date.
    public static func dailyInfo(for date: Date = Date(), calendar: Calendar = .current) -> DailyChallengeInfo {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let key = String(format: "%04d-%02d-%02d", year, month, day)

        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? day
        // Rotate difficulty gracefully across the week (Mon/Tue Easy, Wed/Thu/Fri Medium, Sat/Sun Hard)
        let weekday = calendar.component(.weekday, from: date) // 1 = Sun ... 7 = Sat
        let difficulty: Difficulty
        switch weekday {
        case 2, 3: difficulty = .easy
        case 4, 5, 6: difficulty = .medium
        default: difficulty = .hard
        }

        return DailyChallengeInfo(
            date: calendar.startOfDay(for: date),
            key: key,
            difficulty: difficulty,
            dayNumber: dayOfYear
        )
    }

    /// Generates the deterministic Puzzle of the Day for the specified date.
    public static func generateDaily(for date: Date = Date(), calendar: Calendar = .current) -> GeneratedPuzzle {
        let info = dailyInfo(for: date, calendar: calendar)
        let seed = SeededRNG.stableHash("com.sudoku.daily.\(info.key)")
        return generate(difficulty: info.difficulty, seed: seed, dailyKey: info.key)
    }

    private static let peerTable: [[Int]] = (0..<81).map { index in
        let row = index / 9
        let col = index % 9
        let boxRow = (row / 3) * 3
        let boxCol = (col / 3) * 3

        var result = Set<Int>()
        for i in 0..<9 {
            result.insert(row * 9 + i)
            result.insert(i * 9 + col)
        }
        for r in boxRow..<(boxRow + 3) {
            for c in boxCol..<(boxCol + 3) {
                result.insert(r * 9 + c)
            }
        }
        result.remove(index)
        return result.sorted()
    }

    /// Returns all peer cell indices (same row, column, or 3x3 box), excluding the cell itself.
    public static func peers(of index: Int) -> [Int] {
        guard (0..<81).contains(index) else { return [] }
        return peerTable[index]
    }

    /// Validates whether a complete 81-element board is a valid Sudoku solution.
    public static func isValidCompleteBoard(_ board: [Int]) -> Bool {
        guard board.count == 81 else { return false }
        let expected = Set(1...9)

        for r in 0..<9 {
            let rowVals = Set((0..<9).map { board[r * 9 + $0] })
            if rowVals != expected { return false }
        }
        for c in 0..<9 {
            let colVals = Set((0..<9).map { board[$0 * 9 + c] })
            if colVals != expected { return false }
        }
        for br in stride(from: 0, to: 9, by: 3) {
            for bc in stride(from: 0, to: 9, by: 3) {
                var boxVals = Set<Int>()
                for r in br..<(br + 3) {
                    for c in bc..<(bc + 3) {
                        boxVals.insert(board[r * 9 + c])
                    }
                }
                if boxVals != expected { return false }
            }
        }
        return true
    }

    /// Counts solutions up to `limit` using MRV (minimum remaining values) backtracking with bitmasks.
    public static func countSolutions(_ puzzle: [Int], limit: Int = 2) -> Int {
        var board = puzzle
        var rowMask = Array(repeating: 0, count: 9)
        var colMask = Array(repeating: 0, count: 9)
        var boxMask = Array(repeating: 0, count: 9)

        for idx in 0..<81 {
            let val = board[idx]
            if val != 0 {
                let bit = 1 << val
                let r = idx / 9
                let c = idx % 9
                let b = (r / 3) * 3 + (c / 3)
                if (rowMask[r] & bit) != 0 || (colMask[c] & bit) != 0 || (boxMask[b] & bit) != 0 {
                    return 0
                }
                rowMask[r] |= bit
                colMask[c] |= bit
                boxMask[b] |= bit
            }
        }

        var solutions = 0
        var steps = 0
        let maxSteps = 4_000
        let fullMask = 0x3FE // bits 1...9

        func backtrack() {
            if solutions >= limit || steps >= maxSteps { return }
            steps += 1

            // Pick empty cell with fewest valid candidates (MRV heuristic)
            var bestIdx = -1
            var bestCandidates = 0
            var minCount = 10

            for idx in 0..<81 where board[idx] == 0 {
                let r = idx / 9
                let c = idx % 9
                let b = (r / 3) * 3 + (c / 3)
                let used = rowMask[r] | colMask[c] | boxMask[b]
                let available = fullMask & ~used
                let count = available.nonzeroBitCount
                if count == 0 { return }
                if count < minCount {
                    minCount = count
                    bestIdx = idx
                    bestCandidates = available
                    if count == 1 { break }
                }
            }

            if bestIdx == -1 {
                solutions += 1
                return
            }

            let r = bestIdx / 9
            let c = bestIdx % 9
            let b = (r / 3) * 3 + (c / 3)

            var candidates = bestCandidates
            while candidates != 0 {
                let bit = candidates & -candidates
                candidates ^= bit
                let digit = bit.trailingZeroBitCount

                board[bestIdx] = digit
                rowMask[r] |= bit
                colMask[c] |= bit
                boxMask[b] |= bit

                backtrack()

                board[bestIdx] = 0
                rowMask[r] ^= bit
                colMask[c] ^= bit
                boxMask[b] ^= bit

                if solutions >= limit || steps >= maxSteps { return }
            }
        }

        backtrack()
        return steps >= maxSteps ? limit : solutions
    }

    // MARK: - Private Board Generation

    private static func generateCompleteBoard(using rng: inout SeededRNG) -> [Int] {
        var board = Array(repeating: 0, count: 81)
        var rowMask = Array(repeating: 0, count: 9)
        var colMask = Array(repeating: 0, count: 9)
        var boxMask = Array(repeating: 0, count: 9)

        @discardableResult
        func fill(_ idx: Int) -> Bool {
            if idx == 81 { return true }
            let r = idx / 9
            let c = idx % 9
            let b = (r / 3) * 3 + (c / 3)
            let used = rowMask[r] | colMask[c] | boxMask[b]

            var digits = Array(1...9)
            digits.shuffle(using: &rng)

            for digit in digits {
                let bit = 1 << digit
                if (used & bit) == 0 {
                    board[idx] = digit
                    rowMask[r] |= bit
                    colMask[c] |= bit
                    boxMask[b] |= bit

                    if fill(idx + 1) { return true }

                    board[idx] = 0
                    rowMask[r] ^= bit
                    colMask[c] ^= bit
                    boxMask[b] ^= bit
                }
            }
            return false
        }

        fill(0)
        return board
    }
}
