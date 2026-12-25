#if canImport(UIKit)
import UIKit

@MainActor
public enum Haptics {
    public static var isEnabled: Bool = true

    // Warm only the two most common generators; create heavier ones lazily on first use
    // so cold launch never opens 7 synchronous Taptic Engine IPC channels.
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static var softImpact: UIImpactFeedbackGenerator?
    private static var mediumImpact: UIImpactFeedbackGenerator?
    private static var rigidImpact: UIImpactFeedbackGenerator?
    private static var heavyImpact: UIImpactFeedbackGenerator?
    private static var notificationGenerator: UINotificationFeedbackGenerator?

    private static var cadenceTask: Task<Void, Never>?

    private static var soft: UIImpactFeedbackGenerator {
        if let g = softImpact { return g }
        let g = UIImpactFeedbackGenerator(style: .soft)
        softImpact = g
        return g
    }

    private static var medium: UIImpactFeedbackGenerator {
        if let g = mediumImpact { return g }
        let g = UIImpactFeedbackGenerator(style: .medium)
        mediumImpact = g
        return g
    }

    private static var rigid: UIImpactFeedbackGenerator {
        if let g = rigidImpact { return g }
        let g = UIImpactFeedbackGenerator(style: .rigid)
        rigidImpact = g
        return g
    }

    private static var heavy: UIImpactFeedbackGenerator {
        if let g = heavyImpact { return g }
        let g = UIImpactFeedbackGenerator(style: .heavy)
        heavyImpact = g
        return g
    }

    private static var notification: UINotificationFeedbackGenerator {
        if let g = notificationGenerator { return g }
        let g = UINotificationFeedbackGenerator()
        notificationGenerator = g
        return g
    }

    public static func prepare() {
        guard isEnabled else { return }
        selectionGenerator.prepare()
        lightImpact.prepare()
    }

    public static func selectCell() {
        guard isEnabled else { return }
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
    }

    /// Crisp tactile tap when placing a final digit.
    public static func tapKey() {
        guard isEnabled else { return }
        lightImpact.impactOccurred(intensity: 0.72)
        lightImpact.prepare()
    }

    /// Feather-light tap distinct from final placement when toggling a draft note.
    public static func placeNote() {
        guard isEnabled else { return }
        let g = soft
        g.impactOccurred(intensity: 0.48)
        g.prepare()
    }

    public static func toggleAction() {
        guard isEnabled else { return }
        lightImpact.impactOccurred(intensity: 0.55)
        lightImpact.prepare()
    }

    /// Mechanical click on locking a digit; soft release on unlocking.
    public static func digitLock(locked: Bool) {
        guard isEnabled else { return }
        if locked {
            let g = rigid
            g.impactOccurred(intensity: 0.78)
            g.prepare()
        } else {
            let g = soft
            g.impactOccurred(intensity: 0.52)
            g.prepare()
        }
    }

    /// Gentle two-tap nudge when a smart hint highlights a cell.
    public static func hintFound() {
        guard isEnabled else { return }
        cadenceTask?.cancel()
        soft.impactOccurred(intensity: 0.55)
        cadenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(55))
            guard !Task.isCancelled else { return }
            lightImpact.impactOccurred(intensity: 0.45)
        }
    }

    /// Unmistakable double-bump feedback on an invalid digit placement.
    public static func mistake() {
        guard isEnabled else { return }
        cadenceTask?.cancel()
        rigid.impactOccurred(intensity: 0.75)
        cadenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(45))
            guard !Task.isCancelled else { return }
            notification.notificationOccurred(.error)
        }
    }

    /// Rewarding ascending cadence on row, column, 3×3 box, or all-9 digit clears.
    public static func unitCleared(comboCount: Int, clearedAllOfDigit: Bool) {
        guard isEnabled else { return }
        cadenceTask?.cancel()
        if comboCount >= 2 || clearedAllOfDigit {
            lightImpact.impactOccurred(intensity: 0.75)
            cadenceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(62))
                guard !Task.isCancelled else { return }
                medium.impactOccurred(intensity: 0.9)
                try? await Task.sleep(for: .milliseconds(78))
                guard !Task.isCancelled else { return }
                notification.notificationOccurred(.success)
            }
        } else {
            lightImpact.impactOccurred(intensity: 0.7)
            cadenceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(68))
                guard !Task.isCancelled else { return }
                rigid.impactOccurred(intensity: 0.85)
            }
        }
    }

    /// Celebratory crescendo when the entire board is solved.
    public static func puzzleComplete() {
        guard isEnabled else { return }
        cadenceTask?.cancel()
        soft.impactOccurred(intensity: 0.65)
        cadenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled else { return }
            medium.impactOccurred(intensity: 0.85)
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            rigid.impactOccurred(intensity: 1.0)
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            notification.notificationOccurred(.success)
        }
    }

    /// Heavy descending thud when hitting the 3-mistake limit.
    public static func gameOver() {
        guard isEnabled else { return }
        cadenceTask?.cancel()
        heavy.impactOccurred(intensity: 0.85)
        cadenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            notification.notificationOccurred(.error)
        }
    }

    public static func buttonPress() {
        guard isEnabled else { return }
        let g = medium
        g.impactOccurred(intensity: 0.62)
        g.prepare()
    }
}
#else
@MainActor
public enum Haptics {
    public static var isEnabled: Bool = true
    public static func prepare() {}
    public static func selectCell() {}
    public static func tapKey() {}
    public static func placeNote() {}
    public static func toggleAction() {}
    public static func digitLock(locked: Bool) {}
    public static func hintFound() {}
    public static func mistake() {}
    public static func unitCleared(comboCount: Int, clearedAllOfDigit: Bool) {}
    public static func puzzleComplete() {}
    public static func gameOver() {}
    public static func buttonPress() {}
}
#endif
