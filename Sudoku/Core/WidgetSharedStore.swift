import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

public struct WidgetDailySnapshot: Codable, Equatable, Sendable {
    public let completedDailyKeys: Set<String>
    public let currentStreak: Int
    public let updatedAt: Date

    public init(completedDailyKeys: Set<String>, currentStreak: Int, updatedAt: Date = Date()) {
        self.completedDailyKeys = completedDailyKeys
        self.currentStreak = currentStreak
        self.updatedAt = updatedAt
    }
}

/// Shares lightweight daily status between the main Sudoku app and the WidgetKit extension.
public enum WidgetSharedStore {
    public static let appGroupID = "group.com.striedinger.sudoku"
    private static let snapshotKey = "com.sudoku.widgetSnapshot.v1"

    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    public static func save(completedDailyKeys: Set<String>, currentStreak: Int) {
        let snapshot = WidgetDailySnapshot(
            completedDailyKeys: completedDailyKeys,
            currentStreak: currentStreak
        )
        if let encoded = try? JSONEncoder().encode(snapshot) {
            sharedDefaults.set(encoded, forKey: snapshotKey)
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    public static func load() -> WidgetDailySnapshot {
        guard let raw = sharedDefaults.data(forKey: snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetDailySnapshot.self, from: raw) else {
            return WidgetDailySnapshot(completedDailyKeys: [], currentStreak: 0)
        }
        return decoded
    }
}
