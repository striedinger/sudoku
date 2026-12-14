import Foundation

public enum ScoringSystem {
    /// Points earned for placing a correct digit in a previously empty cell.
    public static func pointsForCorrectPlacement(difficulty: Difficulty, combo: Int) -> Int {
        let base = difficulty.basePointsPerCell
        let streakBonus = min(combo, 10) * 5
        return base + streakBonus
    }

    /// Penalty applied on an incorrect placement (score never drops below 0).
    public static func penaltyForMistake(difficulty: Difficulty) -> Int {
        switch difficulty {
        case .easy: return 25
        case .medium: return 40
        case .hard: return 60
        }
    }

    /// Time bonus awarded upon completing the puzzle.
    public static func completionTimeBonus(difficulty: Difficulty, elapsedSeconds: Int, mistakes: Int) -> Int {
        let remaining = max(0, difficulty.targetTimeSeconds - elapsedSeconds)
        let speedBonus = remaining * 2
        let cleanBonus = mistakes == 0 ? 250 : 0
        return speedBonus + cleanBonus
    }
}
