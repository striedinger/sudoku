import Foundation

#if canImport(ActivityKit) && canImport(UIKit)
import ActivityKit

public struct SudokuActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var progressPercent: Int
        public var isPaused: Bool
        public var elapsedSeconds: Int

        public init(progressPercent: Int, isPaused: Bool, elapsedSeconds: Int) {
            self.progressPercent = progressPercent
            self.isPaused = isPaused
            self.elapsedSeconds = elapsedSeconds
        }
    }

    public var difficultyTitle: String
    public var isDaily: Bool
    public var startDate: Date

    public init(difficultyTitle: String, isDaily: Bool, startDate: Date = Date()) {
        self.difficultyTitle = difficultyTitle
        self.isDaily = isDaily
        self.startDate = startDate
    }
}

/// Manages the optional Lock Screen & Dynamic Island Live Activity for an in-progress puzzle.
@MainActor
public enum LiveActivityManager {
    private static var currentActivity: Activity<SudokuActivityAttributes>?

    public static func start(
        difficultyTitle: String,
        isDaily: Bool,
        progressPercent: Int,
        elapsedSeconds: Int
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        endAll()

        let attributes = SudokuActivityAttributes(
            difficultyTitle: difficultyTitle,
            isDaily: isDaily,
            startDate: Date().addingTimeInterval(TimeInterval(-elapsedSeconds))
        )
        let state = SudokuActivityAttributes.ContentState(
            progressPercent: progressPercent,
            isPaused: false,
            elapsedSeconds: elapsedSeconds
        )
        let content = ActivityContent(state: state, staleDate: nil)
        currentActivity = try? Activity.request(
            attributes: attributes,
            content: content,
            pushType: nil
        )
    }

    public static func update(progressPercent: Int, isPaused: Bool, elapsedSeconds: Int) {
        guard let activity = currentActivity else { return }
        let state = SudokuActivityAttributes.ContentState(
            progressPercent: progressPercent,
            isPaused: isPaused,
            elapsedSeconds: elapsedSeconds
        )
        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            await activity.update(content)
        }
    }

    public static func endAll() {
        let active = Activity<SudokuActivityAttributes>.activities
        currentActivity = nil
        guard !active.isEmpty else { return }
        Task {
            for activity in active {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
#else
@MainActor
public enum LiveActivityManager {
    public static func start(difficultyTitle: String, isDaily: Bool, progressPercent: Int, elapsedSeconds: Int) {}
    public static func update(progressPercent: Int, isPaused: Bool, elapsedSeconds: Int) {}
    public static func endAll() {}
}
#endif
