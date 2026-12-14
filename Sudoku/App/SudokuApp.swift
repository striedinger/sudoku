import SwiftUI

@main
struct SudokuApp: App {
    @State private var scoresModel = ScoresModel(syncOnInit: false)
    @State private var savedGameModel = SavedGameModel(syncOnInit: false)
    @State private var gameCenter = GameCenterManager()
    @State private var settings = AppSettings(syncOnInit: false)
    @State private var pendingDailyDeepLink = false
    @State private var showSplash = true
    @State private var isReady = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isReady {
                    RootTabView(
                        scoresModel: scoresModel,
                        savedGameModel: savedGameModel,
                        gameCenter: gameCenter,
                        settings: settings,
                        pendingDailyDeepLink: $pendingDailyDeepLink
                    )
                }

                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .onOpenURL { url in
                if url.scheme == "sudoku" && url.host == "daily" {
                    pendingDailyDeepLink = true
                }
            }
            .task {
                // Yield once so SplashView paints on the very first frame with zero blocking work.
                await Task.yield()
                isReady = true

                // Kick off non-blocking background warmups while the splash is visible.
                SoundEffects.prepare()
                Haptics.prepare()
                scoresModel.onScoreRecorded = { [gameCenter] entry, streak in
                    gameCenter.submitCompletedGame(entry: entry, dailyStreak: streak)
                }

                // Hold the splash screen long enough to be clearly seen and smooth.
                try? await Task.sleep(for: .milliseconds(750))
                withAnimation(.easeOut(duration: 0.3)) {
                    showSplash = false
                }

                // Defer iCloud KVS sync, widget refresh, and Game Center auth until after first render.
                scoresModel.refreshFromCloud()
                scoresModel.pushWidgetSnapshot()
                savedGameModel.refreshFromCloud()
                settings.syncFromCloud()
                gameCenter.authenticate()
            }
        }
    }
}
