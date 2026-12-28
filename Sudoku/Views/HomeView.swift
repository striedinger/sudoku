import SwiftUI

struct HomeView: View {
    let scoresModel: ScoresModel
    let savedGameModel: SavedGameModel
    let puzzlePool: PuzzlePool
    let settings: AppSettings
    let onStartPuzzle: (GeneratedPuzzle) -> Void
    let onResumeSaved: (SavedGameState) -> Void

    @State private var showSettings = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let info = SudokuEngine.dailyInfo()
        let isTodayCompleted = scoresModel.isDailyCompleted(for: info.key)
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center) {
                    Text("Sudoku")
                        .font(.system(size: 34, weight: .bold, design: .default))
                        .foregroundStyle(.primary)

                    Spacer()

                    Button {
                        Haptics.buttonPress()
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 40, height: 40)
                            .liquidGlass(in: Circle(), interactive: true)
                    }
                    .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.92))
                    .accessibilityLabel("Settings")
                }
                .padding(.top, 16)

                dailyCard(info: info, isCompleted: isTodayCompleted)

                if let saved = savedGameModel.savedGame {
                    continueCard(saved)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("NEW GAME")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 16)

                    VStack(spacing: 0) {
                        ForEach(Array(Difficulty.allCases.enumerated()), id: \.element.id) { index, difficulty in
                            Button {
                                Haptics.buttonPress()
                                onStartPuzzle(puzzlePool.nextPuzzle(for: difficulty))
                            } label: {
                                HStack {
                                    Text(difficulty.title)
                                        .font(.body)
                                        .foregroundStyle(.primary)

                                    Spacer()

                                    if let best = scoresModel.bestTime(for: difficulty) {
                                        Text(TimeFormatter.compact(best))
                                            .font(.body.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("—")
                                            .font(.body)
                                            .foregroundStyle(.tertiary)
                                    }

                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                        .padding(.leading, 4)
                                }
                                .padding(.horizontal, 18)
                                .frame(height: 54)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if index < Difficulty.allCases.count - 1 {
                                Divider()
                                    .padding(.leading, 18)
                            }
                        }
                    }
                    .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            .frame(maxWidth: horizontalSizeClass == .regular ? 600 : .infinity)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .background(AppPalette.canvas)
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: settings)
        }
    }

    private func dailyCard(info: DailyChallengeInfo, isCompleted: Bool) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("PUZZLE OF THE DAY")
                    .font(.caption.weight(.semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)

                Text(info.date.formatted(.dateTime.month(.wide).day()))
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.primary)

                HStack(spacing: 6) {
                    Text(info.difficulty.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if isCompleted {
                        Label("Completed", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.green)
                    }
                }
            }

            Spacer()

            Button {
                Haptics.buttonPress()
                onStartPuzzle(puzzlePool.dailyPuzzle(for: info.date))
            } label: {
                Label(isCompleted ? LocalizedStringKey("Replay") : LocalizedStringKey("Play"), systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: Capsule())
            }
            .buttonStyle(TactileScaleButtonStyle())
        }
        .padding(20)
        .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func continueCard(_ saved: SavedGameState) -> some View {
        let percent = Int((saved.filledPercentage * 100).rounded())
        let label = saved.dailyKey != nil
            ? String(localized: "Daily · \(saved.difficulty.title)")
            : saved.difficulty.title

        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("CONTINUE")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)

                Text(label)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("\(TimeFormatter.mmss(saved.elapsedSeconds))  ·  \(percent)% complete")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(6, geo.size.width * saved.filledPercentage))
                    }
                }
                .frame(width: 132, height: 3.5)
                .padding(.top, 4)
            }

            Spacer()

            Button {
                Haptics.buttonPress()
                onResumeSaved(saved)
            } label: {
                Text("Resume")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
            }
            .buttonStyle(TactileScaleButtonStyle())
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            Haptics.buttonPress()
            onResumeSaved(saved)
        }
    }
}
