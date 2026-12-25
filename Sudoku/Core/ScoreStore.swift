import Foundation

public struct ScoreStoreData: Codable, Equatable, Sendable {
    public var entries: [ScoreEntry]
    public var completedDailyKeys: Set<String>

    public init(entries: [ScoreEntry] = [], completedDailyKeys: Set<String> = []) {
        self.entries = entries
        self.completedDailyKeys = completedDailyKeys
    }
}

/// Persists top scores, best times, and completed Puzzle of the Day records locally
/// and merges seamlessly across devices via iCloud Key-Value Store.
public final class ScoreStore {
    private let defaults: UserDefaults
    private let cloudStore: CloudKeyValueStore?
    private let storageKey: String
    private let maxEntriesPerDifficulty = 20

    public private(set) var data: ScoreStoreData

    public init(
        defaults: UserDefaults = .standard,
        cloudStore: CloudKeyValueStore? = SystemCloudKeyValueStore(),
        storageKey: String = "com.sudoku.localScores.v1",
        syncOnInit: Bool = true
    ) {
        self.defaults = defaults
        self.cloudStore = cloudStore
        self.storageKey = storageKey

        if let raw = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(ScoreStoreData.self, from: raw) {
            self.data = decoded
        } else {
            self.data = ScoreStoreData()
        }

        if syncOnInit {
            _ = syncFromCloud()
        }
    }

    public func record(_ entry: ScoreEntry) {
        data.entries.append(entry)
        if let dailyKey = entry.dailyKey {
            data.completedDailyKeys.insert(dailyKey)
        }
        trimEntries()
        save()
    }

    /// Pulls remote iCloud data and performs a lossless union merge (deduped by entry ID).
    /// Returns `true` if local data changed as a result of the merge.
    @discardableResult
    public func syncFromCloud() -> Bool {
        guard let cloudStore else { return false }
        cloudStore.synchronize()
        guard let raw = cloudStore.data(forKey: storageKey),
              let remote = try? JSONDecoder().decode(ScoreStoreData.self, from: raw) else {
            // Push local data up if cloud is empty and local has records.
            if !data.entries.isEmpty || !data.completedDailyKeys.isEmpty {
                saveToCloudOnly()
            }
            return false
        }

        let before = data
        merge(with: remote)
        if data != before {
            save()
            return true
        }
        // If remote is missing entries we have locally, push merged set back to cloud.
        if remote != data {
            saveToCloudOnly()
        }
        return false
    }

    public func topScores(for difficulty: Difficulty, limit: Int = 10) -> [ScoreEntry] {
        data.entries
            .filter { $0.difficulty == difficulty }
            .sorted(by: Self.scoreRankOrder)
            .prefix(limit)
            .map { $0 }
    }

    public func bestTime(for difficulty: Difficulty) -> Int? {
        data.entries
            .filter { $0.difficulty == difficulty }
            .map(\.elapsedSeconds)
            .min()
    }

    public func highScore(for difficulty: Difficulty) -> Int? {
        data.entries
            .filter { $0.difficulty == difficulty }
            .map(\.score)
            .max()
    }

    public func isDailyCompleted(for key: String) -> Bool {
        data.completedDailyKeys.contains(key)
    }

    /// Consecutive daily puzzles completed ending today (or yesterday if today isn't finished yet).
    public func currentDailyStreak(asOf date: Date = Date(), calendar: Calendar = .current) -> Int {
        var streak = 0
        var cursor = calendar.startOfDay(for: date)

        let todayKey = SudokuEngine.dailyInfo(for: cursor, calendar: calendar).key
        if !data.completedDailyKeys.contains(todayKey) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                return 0
            }
            cursor = yesterday
        }

        while true {
            let key = SudokuEngine.dailyInfo(for: cursor, calendar: calendar).key
            if data.completedDailyKeys.contains(key) {
                streak += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else {
                break
            }
        }
        return streak
    }

    public func clearAll() {
        data = ScoreStoreData()
        save()
    }

    private func merge(with remote: ScoreStoreData) {
        var byID: [UUID: ScoreEntry] = [:]
        for entry in data.entries {
            byID[entry.id] = entry
        }
        for entry in remote.entries {
            byID[entry.id] = entry
        }
        data.entries = Array(byID.values)
        data.completedDailyKeys.formUnion(remote.completedDailyKeys)
        trimEntries()
    }

    /// Strict total order so iCloud merges are commutative, associative, and idempotent.
    private static func scoreRankOrder(_ lhs: ScoreEntry, _ rhs: ScoreEntry) -> Bool {
        if lhs.score != rhs.score { return lhs.score > rhs.score }
        if lhs.elapsedSeconds != rhs.elapsedSeconds { return lhs.elapsedSeconds < rhs.elapsedSeconds }
        if lhs.date != rhs.date { return lhs.date < rhs.date }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    private func trimEntries() {
        var kept: [ScoreEntry] = []
        for diff in Difficulty.allCases {
            let sorted = data.entries
                .filter { $0.difficulty == diff }
                .sorted(by: Self.scoreRankOrder)
            kept.append(contentsOf: sorted.prefix(maxEntriesPerDifficulty))
        }
        data.entries = kept
    }

    private func save() {
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        defaults.set(encoded, forKey: storageKey)
        cloudStore?.set(encoded, forKey: storageKey)
        cloudStore?.synchronize()
    }

    private func saveToCloudOnly() {
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        cloudStore?.set(encoded, forKey: storageKey)
        cloudStore?.synchronize()
    }
}
