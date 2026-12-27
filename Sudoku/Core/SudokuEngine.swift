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
        let fullMask: UInt16 = 0x3FE // bits 1...9

        // Maintain row/col/box occupancy masks and empty cell list incrementally on the stack
        // with zero heap allocations across the entire digging loop.
        withUnsafeTemporaryAllocation(of: UInt16.self, capacity: 27) { masks in
            masks.initialize(repeating: fullMask)
            let rowMask = masks.baseAddress!
            let colMask = rowMask.advanced(by: 9)
            let boxMask = rowMask.advanced(by: 18)

            withUnsafeTemporaryAllocation(of: Int.self, capacity: 81) { emptyBuf in
                let emptyCells = emptyBuf.baseAddress!
                var emptyCount = 0

                // Loop invariant: `puzzle` has a unique solution (`solution`).
                // Therefore, removing `idx` preserves uniqueness iff no valid solution exists
                // with `puzzle[idx] = d` for any `d != backup`.
                for idx in indices {
                    if removed >= targetHoles { break }

                    let backup = puzzle[idx]
                    let bit: UInt16 = 1 << backup
                    let r = rowTable[idx]
                    let c = colTable[idx]
                    let b = boxTable[idx]

                    puzzle[idx] = 0
                    rowMask[r] ^= bit
                    colMask[c] ^= bit
                    boxMask[b] ^= bit

                    let altCandidates = (fullMask & ~(rowMask[r] | colMask[c] | boxMask[b])) & ~bit

                    let isUnique: Bool
                    if altCandidates == 0 {
                        // O(1) fast path: `idx` is already a naked single, so no alternative exists.
                        isUnique = true
                    } else {
                        isUnique = !hasAlternativeSolution(
                            at: idx,
                            altCandidates: altCandidates,
                            rowMask: rowMask,
                            colMask: colMask,
                            boxMask: boxMask,
                            emptyCells: emptyCells,
                            emptyCount: emptyCount
                        )
                    }

                    if isUnique {
                        emptyCells[emptyCount] = idx
                        emptyCount += 1
                        removed += 1
                    } else {
                        puzzle[idx] = backup
                        rowMask[r] |= bit
                        colMask[c] |= bit
                        boxMask[b] |= bit
                    }
                }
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

    /// Computes the consecutive daily puzzle streak ending today (or yesterday if today isn't finished yet).
    public static func dailyStreak(
        completedDailyKeys: Set<String>,
        asOf date: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        var streak = 0
        var cursor = calendar.startOfDay(for: date)

        let todayKey = dailyInfo(for: cursor, calendar: calendar).key
        if !completedDailyKeys.contains(todayKey) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                return 0
            }
            cursor = yesterday
        }

        while true {
            let key = dailyInfo(for: cursor, calendar: calendar).key
            if completedDailyKeys.contains(key) {
                streak += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else {
                break
            }
        }
        return streak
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

    /// Precomputed row/col/box coordinates for O(1) lookup without division in tight solver loops.
    private static let rowTable: [Int] = (0..<81).map { $0 / 9 }
    private static let colTable: [Int] = (0..<81).map { $0 % 9 }
    private static let boxTable: [Int] = (0..<81).map { ($0 / 27) * 3 + (($0 % 9) / 3) }

    /// Returns all peer cell indices (same row, column, or 3x3 box), excluding the cell itself.
    public static func peers(of index: Int) -> [Int] {
        guard (0..<81).contains(index) else { return [] }
        return peerTable[index]
    }

    /// Validates whether a complete 81-element board is a valid Sudoku solution using bitmasks.
    public static func isValidCompleteBoard(_ board: [Int]) -> Bool {
        guard board.count == 81 else { return false }
        let fullMask: UInt16 = 0x3FE
        return withUnsafeTemporaryAllocation(of: UInt16.self, capacity: 27) { masks in
            masks.initialize(repeating: 0)
            let rowMask = masks.baseAddress!
            let colMask = rowMask.advanced(by: 9)
            let boxMask = rowMask.advanced(by: 18)

            for idx in 0..<81 {
                let val = board[idx]
                guard (1...9).contains(val) else { return false }
                let bit: UInt16 = 1 << val
                let r = rowTable[idx]
                let c = colTable[idx]
                let b = boxTable[idx]
                if ((rowMask[r] | colMask[c] | boxMask[b]) & bit) != 0 {
                    return false
                }
                rowMask[r] |= bit
                colMask[c] |= bit
                boxMask[b] |= bit
            }

            for i in 0..<9 {
                if rowMask[i] != fullMask || colMask[i] != fullMask || boxMask[i] != fullMask {
                    return false
                }
            }
            return true
        }
    }

    /// Counts solutions exactly up to `limit` using zero-allocation MRV (minimum remaining values)
    /// backtracking with stack-allocated bitmasks and active empty-cell list.
    public static func countSolutions(_ puzzle: [Int], limit: Int = 2) -> Int {
        guard puzzle.count == 81, limit > 0 else { return 0 }

        return withUnsafeTemporaryAllocation(of: UInt16.self, capacity: 27) { masks in
            masks.initialize(repeating: 0)
            let rowMask = masks.baseAddress!
            let colMask = rowMask.advanced(by: 9)
            let boxMask = rowMask.advanced(by: 18)

            return withUnsafeTemporaryAllocation(of: Int.self, capacity: 81) { emptyBuf in
                let emptyCells = emptyBuf.baseAddress!
                var totalEmpty = 0

                for idx in 0..<81 {
                    let val = puzzle[idx]
                    guard (0...9).contains(val) else { return 0 }
                    if val != 0 {
                        let bit: UInt16 = 1 << val
                        let r = rowTable[idx]
                        let c = colTable[idx]
                        let b = boxTable[idx]
                        if ((rowMask[r] | colMask[c] | boxMask[b]) & bit) != 0 {
                            return 0
                        }
                        rowMask[r] |= bit
                        colMask[c] |= bit
                        boxMask[b] |= bit
                    } else {
                        emptyCells[totalEmpty] = idx
                        totalEmpty += 1
                    }
                }

                var solutions = 0
                solveMRV(
                    depth: 0,
                    totalEmpty: totalEmpty,
                    limit: limit,
                    rowMask: rowMask,
                    colMask: colMask,
                    boxMask: boxMask,
                    emptyCells: emptyCells,
                    solutions: &solutions
                )
                return solutions
            }
        }
    }

    // MARK: - Private Solver & Board Generation

    /// Checks whether any valid solution exists that assigns a digit in `altCandidates` to `cellIdx`.
    private static func hasAlternativeSolution(
        at cellIdx: Int,
        altCandidates: UInt16,
        rowMask: UnsafeMutablePointer<UInt16>,
        colMask: UnsafeMutablePointer<UInt16>,
        boxMask: UnsafeMutablePointer<UInt16>,
        emptyCells: UnsafeMutablePointer<Int>,
        emptyCount: Int
    ) -> Bool {
        let r = rowTable[cellIdx]
        let c = colTable[cellIdx]
        let b = boxTable[cellIdx]

        var candidates = altCandidates
        var found = 0

        while candidates != 0 {
            let bit = candidates & (~candidates &+ 1)
            candidates ^= bit

            rowMask[r] |= bit
            colMask[c] |= bit
            boxMask[b] |= bit

            solveMRV(
                depth: 0,
                totalEmpty: emptyCount,
                limit: 1,
                rowMask: rowMask,
                colMask: colMask,
                boxMask: boxMask,
                emptyCells: emptyCells,
                solutions: &found
            )

            rowMask[r] ^= bit
            colMask[c] ^= bit
            boxMask[b] ^= bit

            if found > 0 { return true }
        }
        return false
    }

    private static func solveMRV(
        depth: Int,
        totalEmpty: Int,
        limit: Int,
        rowMask: UnsafeMutablePointer<UInt16>,
        colMask: UnsafeMutablePointer<UInt16>,
        boxMask: UnsafeMutablePointer<UInt16>,
        emptyCells: UnsafeMutablePointer<Int>,
        solutions: inout Int
    ) {
        if depth == totalEmpty {
            solutions += 1
            return
        }

        let fullMask: UInt16 = 0x3FE
        var bestPos = depth
        var bestCandidates: UInt16 = 0
        var minCount = 10

        for pos in depth..<totalEmpty {
            let idx = emptyCells[pos]
            let used = rowMask[rowTable[idx]] | colMask[colTable[idx]] | boxMask[boxTable[idx]]
            let available = fullMask & ~used
            let count = available.nonzeroBitCount
            if count == 0 { return }
            if count < minCount {
                minCount = count
                bestPos = pos
                bestCandidates = available
                if count == 1 { break }
            }
        }

        let cellIdx = emptyCells[bestPos]
        emptyCells[bestPos] = emptyCells[depth]
        emptyCells[depth] = cellIdx

        let r = rowTable[cellIdx]
        let c = colTable[cellIdx]
        let b = boxTable[cellIdx]

        var candidates = bestCandidates
        while candidates != 0 {
            let bit = candidates & (~candidates &+ 1)
            candidates ^= bit

            rowMask[r] |= bit
            colMask[c] |= bit
            boxMask[b] |= bit

            solveMRV(
                depth: depth + 1,
                totalEmpty: totalEmpty,
                limit: limit,
                rowMask: rowMask,
                colMask: colMask,
                boxMask: boxMask,
                emptyCells: emptyCells,
                solutions: &solutions
            )

            rowMask[r] ^= bit
            colMask[c] ^= bit
            boxMask[b] ^= bit

            if solutions >= limit {
                emptyCells[depth] = emptyCells[bestPos]
                emptyCells[bestPos] = cellIdx
                return
            }
        }

        emptyCells[depth] = emptyCells[bestPos]
        emptyCells[bestPos] = cellIdx
    }

    private static func generateCompleteBoard(using rng: inout SeededRNG) -> [Int] {
        var board = [Int](repeating: 0, count: 81)
        let fullMask: UInt16 = 0x3FE

        withUnsafeTemporaryAllocation(of: UInt16.self, capacity: 27) { masks in
            masks.initialize(repeating: 0)
            let rowMask = masks.baseAddress!
            let colMask = rowMask.advanced(by: 9)
            let boxMask = rowMask.advanced(by: 18)

            // 1. Fill the 3 independent diagonal 3x3 boxes (0, 4, 8) in O(1) with zero conflicts.
            var digits = [1, 2, 3, 4, 5, 6, 7, 8, 9]
            for diag in 0..<3 {
                digits.shuffle(using: &rng)
                let baseRow = diag * 3
                let baseCol = diag * 3
                var k = 0
                for dr in 0..<3 {
                    for dc in 0..<3 {
                        let r = baseRow + dr
                        let c = baseCol + dc
                        let idx = r * 9 + c
                        let d = digits[k]
                        k += 1
                        let bit: UInt16 = 1 << d
                        board[idx] = d
                        rowMask[r] |= bit
                        colMask[c] |= bit
                        boxMask[boxTable[idx]] |= bit
                    }
                }
            }

            // 2. Collect the remaining 54 empty cells and fill with randomized MRV backtracking.
            withUnsafeTemporaryAllocation(of: Int.self, capacity: 54) { emptyBuf in
                let emptyCells = emptyBuf.baseAddress!
                var totalEmpty = 0
                for idx in 0..<81 where board[idx] == 0 {
                    emptyCells[totalEmpty] = idx
                    totalEmpty += 1
                }

                @discardableResult
                func fill(_ depth: Int) -> Bool {
                    if depth == totalEmpty { return true }

                    var bestPos = depth
                    var bestCandidates: UInt16 = 0
                    var minCount = 10

                    for pos in depth..<totalEmpty {
                        let idx = emptyCells[pos]
                        let used = rowMask[rowTable[idx]] | colMask[colTable[idx]] | boxMask[boxTable[idx]]
                        let available = fullMask & ~used
                        let count = available.nonzeroBitCount
                        if count == 0 { return false }
                        if count < minCount {
                            minCount = count
                            bestPos = pos
                            bestCandidates = available
                            if count == 1 { break }
                        }
                    }

                    let cellIdx = emptyCells[bestPos]
                    emptyCells[bestPos] = emptyCells[depth]
                    emptyCells[depth] = cellIdx

                    let r = rowTable[cellIdx]
                    let c = colTable[cellIdx]
                    let b = boxTable[cellIdx]

                    // Extract available digits into a tiny local tuple/stack buffer and Fisher-Yates shuffle.
                    var localDigits = (0, 0, 0, 0, 0, 0, 0, 0, 0)
                    var count = 0
                    var cand = bestCandidates
                    withUnsafeMutablePointer(to: &localDigits) { ptr in
                        ptr.withMemoryRebound(to: Int.self, capacity: 9) { buf in
                            while cand != 0 {
                                let bit = cand & (~cand &+ 1)
                                cand ^= bit
                                buf[count] = bit.trailingZeroBitCount
                                count += 1
                            }
                            if count > 1 {
                                for i in stride(from: count - 1, through: 1, by: -1) {
                                    let j = Int(rng.next() % UInt64(i + 1))
                                    let tmp = buf[i]
                                    buf[i] = buf[j]
                                    buf[j] = tmp
                                }
                            }
                        }
                    }

                    var solved = false
                    withUnsafePointer(to: &localDigits) { ptr in
                        ptr.withMemoryRebound(to: Int.self, capacity: 9) { buf in
                            for i in 0..<count {
                                let digit = buf[i]
                                let bit: UInt16 = 1 << digit
                                board[cellIdx] = digit
                                rowMask[r] |= bit
                                colMask[c] |= bit
                                boxMask[b] |= bit

                                if fill(depth + 1) {
                                    solved = true
                                    return
                                }

                                board[cellIdx] = 0
                                rowMask[r] ^= bit
                                colMask[c] ^= bit
                                boxMask[b] ^= bit
                            }
                        }
                    }

                    if !solved {
                        emptyCells[depth] = emptyCells[bestPos]
                        emptyCells[bestPos] = cellIdx
                    }
                    return solved
                }

                fill(0)
            }
        }

        return board
    }
}
