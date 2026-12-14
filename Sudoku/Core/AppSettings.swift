import Foundation
import Observation

public struct AppSettingsData: Codable, Equatable, Sendable {
    public var highlightMistakes: Bool
    public var autoPruneNotes: Bool
    public var hapticsEnabled: Bool
    public var soundEnabled: Bool
    public var threeMistakeLimit: Bool

    public init(
        highlightMistakes: Bool = true,
        autoPruneNotes: Bool = true,
        hapticsEnabled: Bool = true,
        soundEnabled: Bool = true,
        threeMistakeLimit: Bool = false
    ) {
        self.highlightMistakes = highlightMistakes
        self.autoPruneNotes = autoPruneNotes
        self.hapticsEnabled = hapticsEnabled
        self.soundEnabled = soundEnabled
        self.threeMistakeLimit = threeMistakeLimit
    }
}

@MainActor
@Observable
public final class AppSettings {
    private let defaults: UserDefaults
    private let cloudStore: CloudKeyValueStore?
    private let storageKey: String
    private var syncObserver: NSObjectProtocol?

    public var highlightMistakes: Bool {
        didSet { persist() }
    }
    public var autoPruneNotes: Bool {
        didSet { persist() }
    }
    public var hapticsEnabled: Bool {
        didSet {
            Haptics.isEnabled = hapticsEnabled
            persist()
        }
    }
    public var soundEnabled: Bool {
        didSet {
            SoundEffects.isEnabled = soundEnabled
            persist()
        }
    }
    public var threeMistakeLimit: Bool {
        didSet { persist() }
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

        Haptics.isEnabled = initial.hapticsEnabled
        SoundEffects.isEnabled = initial.soundEnabled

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
        guard let raw = cloudStore.data(forKey: storageKey),
              let remote = try? JSONDecoder().decode(AppSettingsData.self, from: raw) else {
            return
        }
        if remote != currentData {
            highlightMistakes = remote.highlightMistakes
            autoPruneNotes = remote.autoPruneNotes
            hapticsEnabled = remote.hapticsEnabled
            soundEnabled = remote.soundEnabled
            threeMistakeLimit = remote.threeMistakeLimit
        }
    }

    private var currentData: AppSettingsData {
        AppSettingsData(
            highlightMistakes: highlightMistakes,
            autoPruneNotes: autoPruneNotes,
            hapticsEnabled: hapticsEnabled,
            soundEnabled: soundEnabled,
            threeMistakeLimit: threeMistakeLimit
        )
    }

    private func persist() {
        guard let encoded = try? JSONEncoder().encode(currentData) else { return }
        defaults.set(encoded, forKey: storageKey)
        cloudStore?.set(encoded, forKey: storageKey)
        cloudStore?.synchronize()
    }
}
