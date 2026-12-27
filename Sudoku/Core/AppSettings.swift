import Foundation
import Observation

public struct AppSettingsData: Codable, Equatable, Sendable {
    public var highlightMistakes: Bool
    public var autoPruneNotes: Bool
    public var hapticsEnabled: Bool
    public var soundEnabled: Bool
    public var threeMistakeLimit: Bool
    public var zenMode: Bool
    public var updatedAt: Date

    public init(
        highlightMistakes: Bool = true,
        autoPruneNotes: Bool = true,
        hapticsEnabled: Bool = true,
        soundEnabled: Bool = true,
        threeMistakeLimit: Bool = false,
        zenMode: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.highlightMistakes = highlightMistakes
        self.autoPruneNotes = autoPruneNotes
        self.hapticsEnabled = hapticsEnabled
        self.soundEnabled = soundEnabled
        self.threeMistakeLimit = threeMistakeLimit
        self.zenMode = zenMode
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.highlightMistakes = try c.decodeIfPresent(Bool.self, forKey: .highlightMistakes) ?? true
        self.autoPruneNotes = try c.decodeIfPresent(Bool.self, forKey: .autoPruneNotes) ?? true
        self.hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        self.soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        self.threeMistakeLimit = try c.decodeIfPresent(Bool.self, forKey: .threeMistakeLimit) ?? false
        self.zenMode = try c.decodeIfPresent(Bool.self, forKey: .zenMode) ?? false
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

/// Persists user gameplay & feedback preferences locally and syncs them via iCloud KVS.
@MainActor
@Observable
public final class AppSettings {
    /// Optional hook invoked whenever `hapticsEnabled` or `soundEnabled` initializes or changes,
    /// keeping `SudokuCore` decoupled from UIKit/AVFoundation feedback implementations.
    public static var onFeedbackSettingsChanged: (@MainActor (_ hapticsEnabled: Bool, _ soundEnabled: Bool) -> Void)?

    private let defaults: UserDefaults
    private let cloudStore: CloudKeyValueStore?
    private let storageKey: String
    private var syncObserver: NSObjectProtocol?
    private var isApplyingRemote = false

    public var highlightMistakes: Bool {
        didSet { if !isApplyingRemote { persist() } }
    }
    public var autoPruneNotes: Bool {
        didSet { if !isApplyingRemote { persist() } }
    }
    public var hapticsEnabled: Bool {
        didSet {
            Self.onFeedbackSettingsChanged?(hapticsEnabled, soundEnabled)
            if !isApplyingRemote { persist() }
        }
    }
    public var soundEnabled: Bool {
        didSet {
            Self.onFeedbackSettingsChanged?(hapticsEnabled, soundEnabled)
            if !isApplyingRemote { persist() }
        }
    }
    public var threeMistakeLimit: Bool {
        didSet { if !isApplyingRemote { persist() } }
    }
    public var zenMode: Bool {
        didSet { if !isApplyingRemote { persist() } }
    }

    public init(
        defaults: UserDefaults = .standard,
        cloudStore: CloudKeyValueStore? = SystemCloudKeyValueStore(),
        storageKey: String = "com.sudoku.settings.v1",
        observeCloudChanges: Bool = true,
        syncOnInit: Bool = true
    ) {
        self.defaults = defaults
        self.cloudStore = cloudStore
        self.storageKey = storageKey

        let initial: AppSettingsData
        if let raw = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(AppSettingsData.self, from: raw) {
            initial = decoded
        } else {
            initial = AppSettingsData()
        }

        self.highlightMistakes = initial.highlightMistakes
        self.autoPruneNotes = initial.autoPruneNotes
        self.hapticsEnabled = initial.hapticsEnabled
        self.soundEnabled = initial.soundEnabled
        self.threeMistakeLimit = initial.threeMistakeLimit
        self.zenMode = initial.zenMode

        Self.onFeedbackSettingsChanged?(initial.hapticsEnabled, initial.soundEnabled)

        if observeCloudChanges {
            syncObserver = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: NSUbiquitousKeyValueStore.default,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.syncFromCloud()
                }
            }
        }
        if syncOnInit {
            syncFromCloud()
        }
    }

    public func syncFromCloud() {
        guard let cloudStore else { return }
        cloudStore.synchronize()
        guard let remoteRaw = cloudStore.data(forKey: storageKey),
              let remote = try? JSONDecoder().decode(AppSettingsData.self, from: remoteRaw) else {
            return
        }

        let localDate: Date
        if let localRaw = defaults.data(forKey: storageKey),
           let local = try? JSONDecoder().decode(AppSettingsData.self, from: localRaw) {
            localDate = local.updatedAt
        } else {
            localDate = .distantPast
        }

        guard remote.updatedAt > localDate else { return }
        isApplyingRemote = true
        highlightMistakes = remote.highlightMistakes
        autoPruneNotes = remote.autoPruneNotes
        hapticsEnabled = remote.hapticsEnabled
        soundEnabled = remote.soundEnabled
        threeMistakeLimit = remote.threeMistakeLimit
        zenMode = remote.zenMode
        isApplyingRemote = false

        if let encoded = try? JSONEncoder().encode(remote) {
            defaults.set(encoded, forKey: storageKey)
        }
    }

    private func persist() {
        let payload = AppSettingsData(
            highlightMistakes: highlightMistakes,
            autoPruneNotes: autoPruneNotes,
            hapticsEnabled: hapticsEnabled,
            soundEnabled: soundEnabled,
            threeMistakeLimit: threeMistakeLimit,
            zenMode: zenMode,
            updatedAt: Date()
        )
        guard let encoded = try? JSONEncoder().encode(payload) else { return }
        defaults.set(encoded, forKey: storageKey)
        cloudStore?.set(encoded, forKey: storageKey)
        cloudStore?.synchronize()
    }
}
