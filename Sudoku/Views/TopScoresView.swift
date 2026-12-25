import SwiftUI

struct TopScoresView: View {
    let scoresModel: ScoresModel
    let gameCenter: GameCenterManager

    @State private var selectedDifficulty: Difficulty = .medium
    @Namespace private var segmentNamespace

    private var entries: [ScoreEntry] {
        scoresModel.topScores(for: selectedDifficulty, limit: 10)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .center) {
                    Text("Top Scores")
                        .font(.system(size: 34, weight: .bold))

                    Spacer()

                    Button {
                        Haptics.buttonPress()
                        gameCenter.presentLeaderboard(for: selectedDifficulty)
                    } label: {
                        Image(systemName: "trophy")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(gameCenter.isAuthenticated ? Color.accentColor : Color.secondary)
                            .frame(width: 40, height: 40)
                            .liquidGlass(in: Circle(), interactive: true)
                    }
                    .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.92))
                    .accessibilityLabel("Game Center Leaderboards")
                }
                .padding(.top, 16)

                difficultyPicker

                summaryCard

                VStack(alignment: .leading, spacing: 10) {
                    Text("TOP RUNS")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 16)

                    if entries.isEmpty {
                        VStack(spacing: 6) {
                            Text("No completed \(selectedDifficulty.title.lowercased()) games yet")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                            Text("Finish a puzzle to record your score locally.")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                                HStack(spacing: 14) {
                                    Text("\(index + 1)")
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .frame(width: 22, alignment: .leading)

                                    Text("\(entry.score.formatted()) pts")
                                        .font(.body.weight(.medium).monospacedDigit())
                                        .foregroundStyle(.primary)

                                    Spacer()

                                    Text(TimeFormatter.mmss(entry.elapsedSeconds))
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(.secondary)

                                    Text(entry.date.formatted(.dateTime.month(.abbreviated).day()))
                                        .font(.subheadline)
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 56, alignment: .trailing)
                                }
                                .padding(.horizontal, 18)
                                .frame(height: 52)

                                if index < entries.count - 1 {
                                    Divider().padding(.leading, 54)
                                }
                            }
                        }
                        .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .background(AppPalette.canvas)
    }

    private var difficultyPicker: some View {
        HStack(spacing: 4) {
            ForEach(Difficulty.allCases) { difficulty in
                let isSelected = selectedDifficulty == difficulty
                Button {
                    if selectedDifficulty != difficulty {
                        Haptics.selectCell()
                    }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        selectedDifficulty = difficulty
                    }
                } label: {
                    Text(difficulty.title)
                        .font(.subheadline.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(AppPalette.segmentHighlight)
                                    .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "scoreSegment", in: segmentNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .liquidGlass(in: Capsule(), interactive: true)
    }

    private var summaryCard: some View {
        HStack(spacing: 0) {
            VStack(spacing: 6) {
                Text("BEST TIME")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let best = scoresModel.bestTime(for: selectedDifficulty) {
                    Text(TimeFormatter.mmss(best))
                        .font(.system(size: 26, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                } else {
                    Text("—")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selectedDifficulty)

            Divider().frame(height: 44)

            VStack(spacing: 6) {
                Text("HIGH SCORE")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if let high = scoresModel.highScore(for: selectedDifficulty) {
                    Text(high.formatted())
                        .font(.system(size: 26, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                } else {
                    Text("—")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selectedDifficulty)
        }
        .padding(.vertical, 20)
        .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
