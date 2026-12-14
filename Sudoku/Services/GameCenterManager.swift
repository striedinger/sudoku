import Foundation
import Observation

#if canImport(GameKit) && canImport(UIKit)
import GameKit
import UIKit
#endif

public enum GameCenterIDs {
    public enum Leaderboard {
        public static let easyScore = "sudoku.easy.score"
        public static let mediumScore = "sudoku.medium.score"
        public static let hardScore = "sudoku.hard.score"
        public static let dailyScore = "sudoku.daily.score"

        public static func id(for difficulty: Difficulty) -> String {
            switch difficulty {
            case .easy: return easyScore
            case .medium: return mediumScore
            case .hard: return hardScore
            }
        }
    }

    public enum Achievement {
        public static let firstSolve = "sudoku.ach.firstSolve"
        public static let cleanSolve = "sudoku.ach.cleanSolve"
        public static let hardMaster = "sudoku.ach.hardMaster"
        public static let dailyStreak7 = "sudoku.ach.dailyStreak7"
    }
}

@MainActor
@Observable
public final class GameCenterManager: NSObject {
    public private(set) var isAuthenticated = false
    public private(set) var playerDisplayName: String?

    public override init() {
        super.init()
    }

    public func authenticate() {
        #if canImport(GameKit) && canImport(UIKit)
        let localPlayer = GKLocalPlayer.local
        localPlayer.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self else { return }
                if let viewController {
                    self.topViewController()?.present(viewController, animated: true)
                    return
                }
                if error != nil {
                    self.isAuthenticated = false
                    self.playerDisplayName = nil
                    return
                }
                self.isAuthenticated = localPlayer.isAuthenticated
                self.playerDisplayName = localPlayer.isAuthenticated ? localPlayer.displayName : nil
            }
        }
        #endif
    }

    public func submitCompletedGame(entry: ScoreEntry, dailyStreak: Int) {
        #if canImport(GameKit) && canImport(UIKit)
        guard GKLocalPlayer.local.isAuthenticated else { return }

        var leaderboardIDs = [GameCenterIDs.Leaderboard.id(for: entry.difficulty)]
        if entry.dailyKey != nil {
            leaderboardIDs.append(GameCenterIDs.Leaderboard.dailyScore)
        }

        Task {
            do {
                try await GKLeaderboard.submitScore(
                    entry.score,
                    context: entry.elapsedSeconds,
                    player: GKLocalPlayer.local,
                    leaderboardIDs: leaderboardIDs
                )
            } catch {
                // Best-effort submission; local + iCloud scores remain authoritative.
            }
        }

        reportAchievements(entry: entry, dailyStreak: dailyStreak)
        #endif
    }

    public func presentLeaderboard(for difficulty: Difficulty) {
        #if canImport(GameKit) && canImport(UIKit)
        guard GKLocalPlayer.local.isAuthenticated else {
            authenticate()
            return
        }
        let leaderboardID = GameCenterIDs.Leaderboard.id(for: difficulty)
        let vc = GKGameCenterViewController(
            leaderboardID: leaderboardID,
            playerScope: .global,
            timeScope: .allTime
        )
        vc.gameCenterDelegate = self
        topViewController()?.present(vc, animated: true)
        #endif
    }

    public func presentDailyLeaderboard() {
        #if canImport(GameKit) && canImport(UIKit)
        guard GKLocalPlayer.local.isAuthenticated else {
            authenticate()
            return
        }
        let vc = GKGameCenterViewController(
            leaderboardID: GameCenterIDs.Leaderboard.dailyScore,
            playerScope: .global,
            timeScope: .today
        )
        vc.gameCenterDelegate = self
        topViewController()?.present(vc, animated: true)
        #endif
    }

    #if canImport(GameKit) && canImport(UIKit)
    private func reportAchievements(entry: ScoreEntry, dailyStreak: Int) {
        var achievements: [GKAchievement] = []

        let firstSolve = GKAchievement(identifier: GameCenterIDs.Achievement.firstSolve)
        firstSolve.percentComplete = 100
        firstSolve.showsCompletionBanner = true
        achievements.append(firstSolve)

        if entry.mistakes == 0 {
            let clean = GKAchievement(identifier: GameCenterIDs.Achievement.cleanSolve)
            clean.percentComplete = 100
            clean.showsCompletionBanner = true
            achievements.append(clean)
        }

        if entry.difficulty == .hard {
            let hard = GKAchievement(identifier: GameCenterIDs.Achievement.hardMaster)
            hard.percentComplete = 100
            hard.showsCompletionBanner = true
            achievements.append(hard)
        }

        if dailyStreak > 0 {
            let streak = GKAchievement(identifier: GameCenterIDs.Achievement.dailyStreak7)
            streak.percentComplete = min(100.0, (Double(dailyStreak) / 7.0) * 100.0)
            streak.showsCompletionBanner = true
            achievements.append(streak)
        }

        Task {
            try? await GKAchievement.report(achievements)
        }
    }

    private func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              var root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            return nil
        }
        while let presented = root.presentedViewController {
            root = presented
        }
        return root
    }
    #endif
}

#if canImport(GameKit) && canImport(UIKit)
extension GameCenterManager: GKGameCenterControllerDelegate {
    nonisolated public func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor in
            gameCenterViewController.dismiss(animated: true)
        }
    }
}
#endif
