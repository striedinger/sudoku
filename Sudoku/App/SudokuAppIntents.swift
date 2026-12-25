import Foundation

public extension Notification.Name {
    static let sudokuOpenDailyFromIntent = Notification.Name("com.striedinger.sudoku.openDailyFromIntent")
}

#if canImport(AppIntents) && canImport(UIKit)
import AppIntents

@available(iOS 16.0, *)
struct PlayDailySudokuIntent: AppIntent {
    static let title: LocalizedStringResource = "Play Today’s Sudoku"
    static let description = IntentDescription("Opens Today’s Puzzle of the Day in Sudoku.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .sudokuOpenDailyFromIntent, object: nil)
        return .result()
    }
}

@available(iOS 16.0, *)
struct SudokuAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlayDailySudokuIntent(),
            phrases: [
                "Play today’s puzzle in \(.applicationName)",
                "Daily puzzle in \(.applicationName)",
                "Open daily \(.applicationName)"
            ],
            shortTitle: "Today’s Sudoku",
            systemImageName: "calendar"
        )
    }
}
#endif
