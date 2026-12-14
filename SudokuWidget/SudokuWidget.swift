import WidgetKit
import SwiftUI

struct SudokuDailyEntry: TimelineEntry {
    let date: Date
    let dayTitle: String
    let difficultyTitle: String
    let isCompleted: Bool
    let streak: Int
}

struct SudokuDailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> SudokuDailyEntry {
        SudokuDailyEntry(
            date: Date(),
            dayTitle: Date().formatted(.dateTime.month(.abbreviated).day()),
            difficultyTitle: "Medium",
            isCompleted: false,
            streak: 4
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SudokuDailyEntry) -> Void) {
        completion(makeEntry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SudokuDailyEntry>) -> Void) {
        let now = Date()
        let entry = makeEntry(for: now)
        let tomorrow = Calendar.current.startOfDay(
            for: Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        )
        completion(Timeline(entries: [entry], policy: .after(tomorrow)))
    }

    private func makeEntry(for date: Date) -> SudokuDailyEntry {
        let info = SudokuEngine.dailyInfo(for: date)
        let snapshot = WidgetSharedStore.load()
        return SudokuDailyEntry(
            date: date,
            dayTitle: info.date.formatted(.dateTime.month(.abbreviated).day()),
            difficultyTitle: info.difficulty.title,
            isCompleted: snapshot.completedDailyKeys.contains(info.key),
            streak: snapshot.currentStreak
        )
    }
}

struct SudokuWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SudokuDailyEntry

    private var deepLinkURL: URL {
        URL(string: "sudoku://daily")!
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            case .accessoryCircular:
                circularView
            case .accessoryRectangular:
                rectangularView
            default:
                smallView
            }
        }
        .widgetURL(deepLinkURL)
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("DAILY")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if entry.streak > 0 {
                    Label("\(entry.streak)", systemImage: "flame.fill")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.orange)
                }
            }

            Spacer()

            Text(entry.dayTitle)
                .font(.title3.weight(.semibold))

            HStack(spacing: 5) {
                if entry.isCompleted {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Solved")
                        .foregroundStyle(.secondary)
                } else {
                    Text(entry.difficultyTitle)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption.weight(.medium))
        }
        .padding(4)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("PUZZLE OF THE DAY")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(entry.dayTitle)
                    .font(.title2.weight(.semibold))

                HStack(spacing: 8) {
                    Text(entry.difficultyTitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if entry.streak > 0 {
                        Label("\(entry.streak)d streak", systemImage: "flame.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }

            Spacer()

            VStack(spacing: 6) {
                Image(systemName: entry.isCompleted ? "checkmark.circle.fill" : "play.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(entry.isCompleted ? .green : .accentColor)

                Text(entry.isCompleted ? "Solved" : "Play")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 72)
        }
        .padding(4)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var circularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: entry.isCompleted ? "checkmark" : "grid")
                    .font(.caption.weight(.bold))
                Text("\(entry.streak)d")
                    .font(.caption2.weight(.semibold).monospacedDigit())
            }
        }
        .containerBackground(.clear, for: .widget)
    }

    private var rectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: entry.isCompleted ? "checkmark.circle.fill" : "calendar")
                    .font(.caption2)
                Text("Sudoku · \(entry.dayTitle)")
                    .font(.caption.weight(.semibold))
            }
            Text(entry.isCompleted ? "Daily solved · \(entry.streak)d streak" : "\(entry.difficultyTitle) · Tap to play")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .containerBackground(.clear, for: .widget)
    }
}

@main
struct SudokuWidget: Widget {
    let kind = "SudokuDailyWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SudokuDailyProvider()) { entry in
            SudokuWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Puzzle of the Day")
        .description("Track your daily Sudoku streak and jump straight into today's puzzle.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
