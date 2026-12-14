import Foundation

/// Pre-generates puzzles off the main thread so opening any board is instantaneous.
@MainActor
public final class PuzzlePool {
    private var cache: [Difficulty: GeneratedPuzzle] = [:]
    private var dailyCache: [String: GeneratedPuzzle] = [:]
    private var inFlightDifficulties: Set<Difficulty> = []

    public init() {}

    /// Warms up all three difficulty levels and today's Puzzle of the Day in the background.
    public func warmUp() {
        for difficulty in Difficulty.allCases {
            refill(difficulty)
        }
        let today = SudokuEngine.dailyInfo()
        if dailyCache[today.key] == nil {
            let date = today.date
            let key = today.key
            Task.detached(priority: .userInitiated) {
                let puzzle = SudokuEngine.generateDaily(for: date)
                await MainActor.run {
                    self.dailyCache[key] = puzzle
                }
            }
        }
    }

    /// Returns a pre-generated puzzle immediately if ready, and refills the pool in the background.
    public func nextPuzzle(for difficulty: Difficulty) -> GeneratedPuzzle {
        if let ready = cache.removeValue(forKey: difficulty) {
            refill(difficulty)
            return ready
        }
        let generated = SudokuEngine.generate(difficulty: difficulty)
        refill(difficulty)
        return generated
    }

    /// Returns the cached Puzzle of the Day for `date` if available, otherwise generates and caches it.
    public func dailyPuzzle(for date: Date = Date(), calendar: Calendar = .current) -> GeneratedPuzzle {
        let info = SudokuEngine.dailyInfo(for: date, calendar: calendar)
        if let ready = dailyCache[info.key] {
            return ready
        }
        let puzzle = SudokuEngine.generateDaily(for: date, calendar: calendar)
        dailyCache[info.key] = puzzle
        return puzzle
    }

    private func refill(_ difficulty: Difficulty) {
        guard cache[difficulty] == nil, !inFlightDifficulties.contains(difficulty) else { return }
        inFlightDifficulties.insert(difficulty)
        Task.detached(priority: .userInitiated) {
            let puzzle = SudokuEngine.generate(difficulty: difficulty)
            await MainActor.run {
                self.cache[difficulty] = puzzle
                self.inFlightDifficulties.remove(difficulty)
            }
        }
    }
}
