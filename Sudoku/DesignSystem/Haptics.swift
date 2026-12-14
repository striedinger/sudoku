#if canImport(UIKit)
import UIKit

@MainActor
public enum Haptics {
    public static var isEnabled: Bool = true

    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    public static func prepare() {
        guard isEnabled else { return }
        selectionGenerator.prepare()
        lightImpact.prepare()
        mediumImpact.prepare()
        rigidImpact.prepare()
        notificationGenerator.prepare()
    }

    public static func selectCell() {
        guard isEnabled else { return }
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
    }

    public static func tapKey() {
        guard isEnabled else { return }
        lightImpact.impactOccurred(intensity: 0.7)
    }

    public static func toggleAction() {
        guard isEnabled else { return }
        lightImpact.impactOccurred(intensity: 0.55)
    }

    public static func mistake() {
        guard isEnabled else { return }
        notificationGenerator.notificationOccurred(.error)
    }

    public static func unitCleared(comboCount: Int, clearedAllOfDigit: Bool) {
        guard isEnabled else { return }
        if comboCount >= 2 || clearedAllOfDigit {
            lightImpact.impactOccurred(intensity: 0.75)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(65))
                mediumImpact.impactOccurred(intensity: 0.9)
                try? await Task.sleep(for: .milliseconds(80))
                notificationGenerator.notificationOccurred(.success)
            }
        } else {
            lightImpact.impactOccurred(intensity: 0.7)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(70))
                rigidImpact.impactOccurred(intensity: 0.85)
            }
        }
    }

    public static func puzzleComplete() {
        guard isEnabled else { return }
        mediumImpact.impactOccurred(intensity: 0.85)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(85))
            rigidImpact.impactOccurred(intensity: 1.0)
            try? await Task.sleep(for: .milliseconds(105))
            notificationGenerator.notificationOccurred(.success)
        }
    }

    public static func buttonPress() {
        guard isEnabled else { return }
        mediumImpact.impactOccurred(intensity: 0.65)
    }
}
#else
@MainActor
public enum Haptics {
    public static var isEnabled: Bool = true
    public static func prepare() {}
    public static func selectCell() {}
    public static func tapKey() {}
    public static func toggleAction() {}
    public static func mistake() {}
    public static func unitCleared(comboCount: Int, clearedAllOfDigit: Bool) {}
    public static func puzzleComplete() {}
    public static func buttonPress() {}
}
#endif
