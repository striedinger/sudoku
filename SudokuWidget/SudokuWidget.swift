import ActivityKit
import SwiftUI
import WidgetKit

struct SudokuDailyEntry: TimelineEntry {
    let date: Date
    let dayNumber: Int
    let difficultyTitle: String
    let isCompleted: Bool
    let streak: Int
}

struct SudokuDailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> SudokuDailyEntry {
        SudokuDailyEntry(
            date: Date(),
            dayNumber: 120,
            difficultyTitle: "Medium",
            isCompleted: false,
            streak: 4
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SudokuDailyEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SudokuDailyEntry>) -> Void) {
        let entry = currentEntry()
        let calendar = Calendar.current
        let nextMidnight = calendar.nextDate(
            after: Date(),
            matching: DateComponents(hour: 0, minute: 1),
            matchingPolicy: .nextTime
        ) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(nextMidnight)))
    }

    private func currentEntry() -> SudokuDailyEntry {
        let now = Date()
        let info = SudokuEngine.dailyInfo(for: now)
        let snapshot = WidgetSharedStore.load()
        let liveStreak = SudokuEngine.dailyStreak(
            completedDailyKeys: snapshot.completedDailyKeys,
            asOf: now
        )
        return SudokuDailyEntry(
            date: now,
            dayNumber: info.dayNumber,
            difficultyTitle: info.difficulty.title,
            isCompleted: snapshot.completedDailyKeys.contains(info.key),
            streak: liveStreak
        )
    }
}

struct SudokuWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SudokuDailyEntry

    var body: some View {
        switch family {
        case .systemSmall:
            smallView
        case .systemMedium:
            mediumView
        case .accessoryCircular:
            accessoryCircularView
        case .accessoryRectangular:
            accessoryRectangularView
        default:
            smallView
        }
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("SUDOKU")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: entry.isCompleted ? "checkmark.circle.fill" : "circle.grid.3x3.fill")
                    .font(.subheadline)
                    .foregroundStyle(entry.isCompleted ? Color.green : Color.accentColor)
            }

            Spacer()

            Text("Daily #\(entry.dayNumber)")
                .font(.headline)
                .foregroundStyle(.primary)

            Text(entry.difficultyTitle)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                Text("\(entry.streak)d streak")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .widgetURL(URL(string: "sudoku://daily"))
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("PUZZLE OF THE DAY")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text("Daily #\(entry.dayNumber)")
                    .font(.title3.weight(.bold))

                Text(entry.difficultyTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Text("\(entry.streak) day streak")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(spacing: 8) {
                Image(systemName: entry.isCompleted ? "checkmark.circle.fill" : "play.circle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(entry.isCompleted ? Color.green : Color.accentColor)
                Text(entry.isCompleted ? LocalizedStringKey("Solved") : LocalizedStringKey("Play"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(entry.isCompleted ? Color.green : Color.accentColor)
            }
            .frame(width: 84)
        }
        .widgetURL(URL(string: "sudoku://daily"))
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var accessoryCircularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: entry.isCompleted ? "checkmark" : "squareshape.split.3x3")
                    .font(.system(size: 14, weight: .semibold))
                Text("\(entry.streak)")
                    .font(.caption2.weight(.bold).monospacedDigit())
            }
        }
        .widgetURL(URL(string: "sudoku://daily"))
        .containerBackground(.clear, for: .widget)
    }

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Sudoku · \(entry.difficultyTitle)")
                .font(.headline)
            if entry.isCompleted {
                Text("Today solved · \(entry.streak)d streak")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Daily #\(entry.dayNumber) ready")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .widgetURL(URL(string: "sudoku://daily"))
        .containerBackground(.clear, for: .widget)
    }
}

struct SudokuDailyWidget: Widget {
    let kind = "SudokuDailyWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SudokuDailyProvider()) { entry in
            SudokuWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Daily Sudoku")
        .description("Track your daily streak and jump straight into today’s puzzle.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct SudokuLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SudokuActivityAttributes.self) { context in
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    if context.attributes.isDaily {
                        Text("Daily · \(context.attributes.difficultyTitle)")
                            .font(.headline)
                    } else {
                        Text("Sudoku · \(context.attributes.difficultyTitle)")
                            .font(.headline)
                    }
                    ProgressView(value: Double(context.state.progressPercent), total: 100)
                        .tint(.accentColor)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    if context.state.isPaused {
                        Text("Paused")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(context.state.timerStartDate, style: .timer)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    Text("\(context.state.progressPercent)%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .widgetURL(URL(string: "sudoku://resume"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(context.attributes.difficultyTitle)
                        .font(.subheadline.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isPaused {
                        Text("Paused")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(context.state.timerStartDate, style: .timer)
                            .font(.subheadline.monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        ProgressView(value: Double(context.state.progressPercent), total: 100)
                            .tint(.accentColor)
                        Text("\(context.state.progressPercent)%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: "squareshape.split.3x3")
                    .foregroundStyle(Color.accentColor)
            } compactTrailing: {
                Text("\(context.state.progressPercent)%")
                    .font(.caption2.weight(.semibold).monospacedDigit())
            } minimal: {
                Image(systemName: "squareshape.split.3x3")
                    .foregroundStyle(Color.accentColor)
            }
            .widgetURL(URL(string: "sudoku://resume"))
        }
    }
}

@main
struct SudokuWidgetBundle: WidgetBundle {
    var body: some Widget {
        SudokuDailyWidget()
        SudokuLiveActivityWidget()
    }
}
