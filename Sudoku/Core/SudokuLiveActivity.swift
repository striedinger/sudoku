import Foundation

#if canImport(ActivityKit) && canImport(UIKit)
import ActivityKit

public struct SudokuActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var progressPercent: Int
        public var isPaused: Bool
        public var elapsedSeconds: Int
        public var timerStartDate: Date

        public init(
            progressPercent: Int,
            isPaused: Bool,
            elapsedSeconds: Int,
            timerStartDate: Date = Date()
        ) {
            self.progressPercent = progressPercent
            self.isPaused = isPaused
            self.elapsedSeconds = elapsedSeconds
            self.timerStartDate = timerStartDate
        }
    }

    public var difficultyTitle: String
    public var isDaily: Bool

    public init(difficultyTitle: String, isDaily: Bool) {
        self.difficultyTitle = difficultyTitle
        self.isDaily = isDaily
    }
}

/// Manages the optional Lock Screen & Dynamic Island Live Activity for an in-progress puzzle.
@MainActor
public enum LiveActivityManager {
    private static var currentActivityID: String?

    public static func start(
        difficultyTitle: String,
        isDaily: Bool,
        progressPercent: Int,
        elapsedSeconds: Int
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        if currentActivityID != nil {
            update(progressPercent: progressPercent, isPaused: false, elapsedSeconds: elapsedSeconds)
            return
        }
        endAll()

        let attributes = SudokuActivityAttributes(
            difficultyTitle: difficultyTitle,
            isDaily: isDaily
        )
        let state = SudokuActivityAttributes.ContentState(
            progressPercent: progressPercent,
            isPaused: false,
            elapsedSeconds: elapsedSeconds,
            timerStartDate: Date().addingTimeInterval(TimeInterval(-elapsedSeconds))
        )
        let content = ActivityContent(state: state, staleDate: nil)
        currentActivityID = (try? Activity.request(
            attributes: attributes,
            content: content,
            pushType: nil
        ))?.id
    }

    public static func update(progressPercent: Int, isPaused: Bool, elapsedSeconds: Int) {
        guard let id = currentActivityID else { return }
        let state = SudokuActivityAttributes.ContentState(
            progressPercent: progressPercent,
            isPaused: isPaused,
            elapsedSeconds: elapsedSeconds,
            timerStartDate: Date().addingTimeInterval(TimeInterval(-elapsedSeconds))
        )
        updateActivity(id: id, state: state)
    }

    public static func endAll() {
        currentActivityID = nil
        endAllActivities()
    }

    private nonisolated static func updateActivity(
        id: String,
        state: SudokuActivityAttributes.ContentState
    ) {
        Task {
            let content = ActivityContent(state: state, staleDate: nil)
            if let activity = Activity<SudokuActivityAttributes>.activities.first(where: { $0.id == id }) {
                await activity.update(content)
            }
        }
    }

    private nonisolated static func endAllActivities() {
        Task {
            for activity in Activity<SudokuActivityAttributes>.activities {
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
