import WidgetKit
import SwiftUI

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct SnapshotProvider: TimelineProvider {
    private static let sample = WidgetSnapshot(
        monthKey: MonthKey.key(for: Date()), monthTitle: MonthKey.title(MonthKey.key(for: Date())),
        moneyLeft: 307.88,
        top: [CategoryLeft(name: "Groceries", left: 30, budget: 180),
              CategoryLeft(name: "Leisure & eating out", left: 20, budget: 60),
              CategoryLeft(name: "Household & other", left: 10, budget: 40)],
        updatedAt: Date())

    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: context.isPreview ? Self.sample : AppGroupSnapshotStore.shared.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let entry = SnapshotEntry(date: now, snapshot: AppGroupSnapshotStore.shared.load())
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 3600)
        completion(Timeline(entries: [entry], policy: .after(Calendar.current.nextDate(
            after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) ?? midnight)))
    }
}

struct ExpenseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private enum Content {
        case missing
        case stale
        case ready(WidgetSnapshot)
    }

    private var content: Content {
        guard let s = entry.snapshot else { return .missing }
        return s.monthKey == MonthKey.key(for: entry.date) ? .ready(s) : .stale
    }

    private func color(_ v: Decimal) -> Color { v < 0 ? .red : .green }

    var body: some View {
        Group {
            switch content {
            case .missing: message("Open Expense Tracker once")
            case .stale: message("New month – open the app")
            case .ready(let s): ready(s)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder
    private func message(_ text: String) -> some View {
        switch family {
        case .accessoryInline: Text(text)
        default: Text(text).font(.footnote).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private func ready(_ s: WidgetSnapshot) -> some View {
        switch family {
        case .accessoryInline:
            Text("Left: \(Formatters.currency(s.moneyLeft, code: s.currencyCode))")
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text("Left").font(.system(size: 9))
                Text(Formatters.currency(s.moneyLeft, code: s.currencyCode)).font(.system(size: 12, weight: .bold))
                    .minimumScaleFactor(0.4).lineLimit(1)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("Left this month").font(.caption)
                Text(Formatters.currency(s.moneyLeft, code: s.currencyCode)).font(.title3.bold()).minimumScaleFactor(0.6).lineLimit(1)
            }
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                summary(s)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(s.top, id: \.name) { c in
                        HStack {
                            Text(c.name).font(.caption).lineLimit(1)
                            Spacer()
                            Text(Formatters.currency(c.left, code: s.currencyCode)).font(.caption.bold()).foregroundStyle(c.left < 0 ? .red : .primary)
                        }
                    }
                }
            }
        default:
            summary(s)
        }
    }

    private func summary(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.monthTitle).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text("Left").font(.caption)
            Text(Formatters.currency(s.moneyLeft, code: s.currencyCode)).font(.title2.bold()).foregroundStyle(color(s.moneyLeft))
                .minimumScaleFactor(0.5).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

@main
struct ExpenseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ExpenseWidget", provider: SnapshotProvider()) { entry in
            ExpenseWidgetView(entry: entry)
        }
        .configurationDisplayName("Money left")
        .description("Money left this month and your biggest remaining budgets.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}
