import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case play
    case daily
    case scores

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .play: return "Play"
        case .daily: return "Daily"
        case .scores: return "Scores"
        }
    }

    var systemImage: String {
        switch self {
        case .play: return "play.fill"
        case .daily: return "calendar"
        case .scores: return "trophy.fill"
        }
    }
}

struct ActiveGamePresentation: Identifiable, Equatable {
    let id = UUID()
    let viewModel: GameViewModel

    static func == (lhs: ActiveGamePresentation, rhs: ActiveGamePresentation) -> Bool {
        lhs.id == rhs.id
    }
}

struct RootTabView: View {
    let scoresModel: ScoresModel
    let savedGameModel: SavedGameModel
    let gameCenter: GameCenterManager
    let settings: AppSettings
    let puzzlePool: PuzzlePool
    @Binding var pendingDailyDeepLink: Bool
    @Binding var pendingResumeDeepLink: Bool

    @State private var selectedTab: AppTab = .play
    @State private var activeGame: ActiveGamePresentation?
    @State private var pendingNewPuzzle: GeneratedPuzzle?
    @State private var showOverwriteAlert = false

    var body: some View {
        ZStack {
            ZStack(alignment: .bottom) {
                Group {
                    switch selectedTab {
                    case .play:
                        HomeView(
                            scoresModel: scoresModel,
                            savedGameModel: savedGameModel,
                            puzzlePool: puzzlePool,
                            settings: settings,
                            onStartPuzzle: { requestStartNewGame($0) },
                            onResumeSaved: { resumeSavedGame($0) }
                        )
                    case .daily:
                        DailyView(
                            scoresModel: scoresModel,
                            puzzlePool: puzzlePool,
                            onStartPuzzle: { requestStartNewGame($0) }
                        )
                    case .scores:
                        TopScoresView(scoresModel: scoresModel, gameCenter: gameCenter)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                FloatingLiquidGlassTabBar(selectedTab: $selectedTab)
                    .padding(.bottom, 10)
            }
            .background(AppPalette.canvas.ignoresSafeArea())
            .accessibilityHidden(activeGame != nil)

            // Direct in-tree presentation avoids UIHostingController + modal presentation
            // allocation overhead so opening or resuming a board starts on frame 1.
            if let presentation = activeGame {
                GameView(
                    viewModel: presentation.viewModel,
                    onClose: {
                        withAnimation(.easeOut(duration: 0.2)) {
                            activeGame = nil
                        }
                    },
                    onPlayAgain: {
                        let difficulty = presentation.viewModel.difficulty
                        let fresh = puzzlePool.nextPuzzle(for: difficulty)
                        startNewGame(fresh)
                    }
                )
                .id(presentation.id)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .opacity
                ))
                .zIndex(2)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.92), value: activeGame?.id)
        .onChange(of: pendingDailyDeepLink) { _, shouldOpen in
            guard shouldOpen else { return }
            pendingDailyDeepLink = false
            selectedTab = .daily
            let today = SudokuEngine.dailyInfo()
            if let saved = savedGameModel.savedGame, saved.dailyKey == today.key {
                resumeSavedGame(saved)
            } else {
                requestStartNewGame(puzzlePool.dailyPuzzle(for: today.date))
            }
        }
        .onChange(of: pendingResumeDeepLink) { _, shouldResume in
            guard shouldResume else { return }
            pendingResumeDeepLink = false
            if activeGame == nil, let saved = savedGameModel.savedGame {
                resumeSavedGame(saved)
            }
        }
        .alert("Replace Current Game?", isPresented: $showOverwriteAlert) {
            Button("Start New Game", role: .destructive) {
                if let puzzle = pendingNewPuzzle {
                    pendingNewPuzzle = nil
                    savedGameModel.clear()
                    startNewGame(puzzle)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingNewPuzzle = nil
            }
        } message: {
            if let saved = savedGameModel.savedGame {
                let name = saved.dailyKey != nil
                    ? String(localized: "Daily · \(saved.difficulty.title)")
                    : saved.difficulty.title
                Text("Your unfinished \(name) game (\(TimeFormatter.mmss(saved.elapsedSeconds))) will be lost.")
            } else {
                Text("Your unfinished game will be lost.")
            }
        }
    }

    private func requestStartNewGame(_ puzzle: GeneratedPuzzle) {
        if savedGameModel.savedGame != nil {
            pendingNewPuzzle = puzzle
            showOverwriteAlert = true
        } else {
            startNewGame(puzzle)
        }
    }

    private func startNewGame(_ puzzle: GeneratedPuzzle) {
        let vm = GameViewModel(
            puzzle: puzzle,
            scoresModel: scoresModel,
            savedGameModel: savedGameModel,
            settings: settings
        )
        withAnimation(.spring(response: 0.28, dampingFraction: 0.92)) {
            activeGame = ActiveGamePresentation(viewModel: vm)
        }
    }

    private func resumeSavedGame(_ saved: SavedGameState) {
        let vm = GameViewModel(
            savedState: saved,
            scoresModel: scoresModel,
            savedGameModel: savedGameModel,
            settings: settings
        )
        withAnimation(.spring(response: 0.28, dampingFraction: 0.92)) {
            activeGame = ActiveGamePresentation(viewModel: vm)
        }
    }
}

private struct FloatingLiquidGlassTabBar: View {
    @Binding var selectedTab: AppTab
    @Namespace private var tabNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    if selectedTab != tab {
                        Haptics.selectCell()
                    }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 16, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .frame(width: 84, height: 50)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.primary.opacity(0.09))
                                .matchedGeometryEffect(id: "activeTabLens", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .liquidGlass(in: Capsule(), interactive: true)
    }
}
