import SwiftUI

@main
struct SudokuApp: App {
    @State private var scoresModel = ScoresModel(syncOnInit: false)
    @State private var savedGameModel = SavedGameModel(syncOnInit: false)
    @State private var gameCenter = GameCenterManager()
    @State private var settings = AppSettings(syncOnInit: false)
    @State private var puzzlePool = PuzzlePool()
    @State private var pendingDailyDeepLink = false
    @State private var pendingResumeDeepLink = false
    @State private var showSplash = true

    init() {
        AppSettings.onFeedbackSettingsChanged = { hapticsEnabled, soundEnabled in
            Haptics.isEnabled = hapticsEnabled
            SoundEffects.isEnabled = soundEnabled
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootTabView(
                    scoresModel: scoresModel,
                    savedGameModel: savedGameModel,
                    gameCenter: gameCenter,
                    settings: settings,
                    puzzlePool: puzzlePool,
                    pendingDailyDeepLink: $pendingDailyDeepLink,
                    pendingResumeDeepLink: $pendingResumeDeepLink
                )

                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.16)) {
                                showSplash = false
                            }
                        }
                }
            }
            .onOpenURL { url in
                guard url.scheme == "sudoku" else { return }
                if url.host == "daily" {
                    showSplash = false
                    pendingDailyDeepLink = true
                } else if url.host == "resume" {
                    showSplash = false
                    pendingResumeDeepLink = true
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .sudokuOpenDailyFromIntent)) { _ in
                showSplash = false
                pendingDailyDeepLink = true
            }
            .task {
                // Start pre-generating puzzles off the main thread immediately (sub-millisecond).
                puzzlePool.warmUp()
                scoresModel.onScoreRecorded = { [gameCenter] entry, streak in
                    gameCenter.submitCompletedGame(entry: entry, dailyStreak: streak)
                }

                // Brief, crisp splash reveal instead of a long artificial wait.
                try? await Task.sleep(for: .milliseconds(220))
                if showSplash {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showSplash = false
                    }
                }

                // Sync initial feedback toggles & warm up audio/haptics off-critical-path once Home is visible.
                Haptics.isEnabled = settings.hapticsEnabled
                SoundEffects.isEnabled = settings.soundEnabled
                SoundEffects.prepare()
                Haptics.prepare()

                // Defer iCloud KVS sync, widget refresh, and Game Center auth so first tap is uncontested.
                try? await Task.sleep(for: .milliseconds(250))
                scoresModel.refreshFromCloud()
                scoresModel.pushWidgetSnapshot()
                savedGameModel.refreshFromCloud()
                settings.syncFromCloud()
                gameCenter.authenticate()
            }
        }
    }
}
