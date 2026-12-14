import SwiftUI

struct DailyView: View {
    let scoresModel: ScoresModel
    let puzzlePool: PuzzlePool
    let onStartPuzzle: (GeneratedPuzzle) -> Void

    private let calendar = Calendar.current

    private var todayInfo: DailyChallengeInfo {
        SudokuEngine.dailyInfo(calendar: calendar)
    }

    private var monthDays: [Date?] {
        let now = Date()
        guard let monthInterval = calendar.dateInterval(of: .month, for: now),
              let firstWeekday = calendar.dateComponents([.weekday], from: monthInterval.start).weekday,
              let dayRange = calendar.range(of: .day, in: .month, for: now) else {
            return []
        }

        let leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7
        var result: [Date?] = Array(repeating: nil, count: leadingBlanks)

        for day in dayRange {
            if let date = calendar.date(bySetting: .day, value: day, of: monthInterval.start) {
                result.append(date)
            }
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Daily")
                    .font(.system(size: 34, weight: .bold))
                    .padding(.top, 16)

                // Summary strip
                HStack(spacing: 0) {
                    VStack(spacing: 4) {
                        Text("STREAK")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("\(scoresModel.currentDailyStreak())")
                            .font(.system(size: 26, weight: .semibold).monospacedDigit())
                    }
                    .frame(maxWidth: .infinity)

                    Divider().frame(height: 36)

                    VStack(spacing: 4) {
                        Text("TODAY")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(todayInfo.difficulty.title)
                            .font(.system(size: 22, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.vertical, 18)
                .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                // Current month calendar
                VStack(alignment: .leading, spacing: 14) {
                    Text(Date().formatted(.dateTime.month(.wide).year()).uppercased())
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)

                    let weekdays = calendar.veryShortWeekdaySymbols
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 10) {
                        ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                            Text(symbol)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }

                        ForEach(Array(monthDays.enumerated()), id: \.offset) { _, date in
                            if let date {
                                dayCell(for: date)
                            } else {
                                Color.clear.frame(height: 38)
                            }
                        }
                    }
                }
                .padding(18)
                .background(AppPalette.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                Button {
                    Haptics.buttonPress()
                    onStartPuzzle(puzzlePool.dailyPuzzle(for: todayInfo.date, calendar: calendar))
                } label: {
                    Text(scoresModel.isDailyCompleted(for: todayInfo.key) ? "Replay Today's Puzzle" : "Play Today's Puzzle")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .background(AppPalette.canvas)
    }

    @ViewBuilder
    private func dayCell(for date: Date) -> some View {
        let info = SudokuEngine.dailyInfo(for: date, calendar: calendar)
        let isToday = calendar.isDateInToday(date)
        let isFuture = calendar.startOfDay(for: date) > calendar.startOfDay(for: Date())
        let isCompleted = scoresModel.isDailyCompleted(for: info.key)
        let dayNum = calendar.component(.day, from: date)

        Button {
            if !isFuture {
                Haptics.buttonPress()
                onStartPuzzle(puzzlePool.dailyPuzzle(for: date, calendar: calendar))
            }
        } label: {
            ZStack {
                if isCompleted {
                    Circle().fill(Color.accentColor)
                } else if isToday {
                    Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                }

                Text("\(dayNum)")
                    .font(.subheadline.weight(isToday || isCompleted ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(
                        isCompleted ? Color.white :
                        isFuture ? Color.secondary.opacity(0.35) :
                        Color.primary
                    )
            }
            .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
    }
}
