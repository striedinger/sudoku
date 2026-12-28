import SwiftUI

struct DailyView: View {
    let scoresModel: ScoresModel
    let puzzlePool: PuzzlePool
    let onStartPuzzle: (GeneratedPuzzle) -> Void

    private var weekDays: [(label: String, key: String, isToday: Bool, isFuture: Bool)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today) // 1 = Sun ... 7 = Sat
        let daysSinceMonday = (weekday + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -daysSinceMonday, to: today) else {
            return []
        }
        let symbols = calendar.veryShortWeekdaySymbols // Sun...Sat
        let labels = symbols.count == 7 ? Array(symbols[1...6]) + [symbols[0]] : ["M", "T", "W", "T", "F", "S", "S"]
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: monday) else { return nil }
            let dayInfo = SudokuEngine.dailyInfo(for: date, calendar: calendar)
            return (
                label: labels[offset],
                key: dayInfo.key,
                isToday: calendar.isDate(date, inSameDayAs: today),
                isFuture: date > today
            )
        }
    }

    var body: some View {
        let info = SudokuEngine.dailyInfo()
        let isCompleted = scoresModel.isDailyCompleted(for: info.key)
        let streak = scoresModel.currentDailyStreak()

        ZStack {
            AppPalette.canvas.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    HStack {
                        Text("Daily")
                            .font(.system(size: 34, weight: .bold))
                            .tracking(-0.4)
                        Spacer()
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)

                    VStack(spacing: 26) {
                        VStack(spacing: 8) {
                            Text(info.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)

                            Text("Puzzle #\(info.dayNumber)")
                                .font(.system(size: 32, weight: .bold))
                                .tracking(-0.4)

                            Text(info.difficulty.title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }

                        weekStrip

                        HStack(spacing: 32) {
                            VStack(spacing: 4) {
                                Text("\(streak)")
                                    .font(.title2.weight(.semibold).monospacedDigit())
                                    .contentTransition(.numericText())
                                Text("Day Streak")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Divider()
                                .frame(height: 32)

                            VStack(spacing: 4) {
                                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                                    .font(.title2)
                                    .foregroundStyle(isCompleted ? Color.accentColor : Color.secondary.opacity(0.5))
                                    .contentTransition(.symbolEffect(.replace))
                                Text(isCompleted ? LocalizedStringKey("Solved") : LocalizedStringKey("Unsolved"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Button {
                            Haptics.buttonPress()
                            onStartPuzzle(puzzlePool.dailyPuzzle(for: info.date))
                        } label: {
                            Text(isCompleted ? LocalizedStringKey("Play Again") : LocalizedStringKey("Play Today’s Puzzle"))
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(Color.accentColor, in: Capsule())
                        }
                        .buttonStyle(TactileScaleButtonStyle())
                    }
                    .padding(24)
                    .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 20)
                }
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 100)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(weekDays, id: \.key) { day in
                let done = scoresModel.isDailyCompleted(for: day.key)
                VStack(spacing: 6) {
                    Text(day.label)
                        .font(.system(size: 11, weight: day.isToday ? .semibold : .medium))
                        .foregroundStyle(day.isToday ? Color.primary : Color.secondary)

                    ZStack {
                        if done {
                            Circle()
                                .fill(Color.accentColor)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                        } else if day.isToday {
                            Circle()
                                .strokeBorder(Color.accentColor, lineWidth: 1.5)
                        } else {
                            Circle()
                                .fill(Color.primary.opacity(day.isFuture ? 0.04 : 0.08))
                        }
                    }
                    .frame(width: 26, height: 26)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.label), \(done ? "Completed" : (day.isToday ? "Today, unsolved" : "Not completed"))")
            }
        }
        .padding(.vertical, 4)
    }
}
