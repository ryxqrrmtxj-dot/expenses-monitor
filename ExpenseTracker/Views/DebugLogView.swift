import SwiftUI
import SwiftData

struct DebugLogView: View {
    @Query(sort: \IntentLog.timestamp, order: .reverse) private var logs: [IntentLog]

    var body: some View {
        Group {
            List(logs.prefix(50)) { log in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Image(systemName: log.success ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(log.success ? .green : .red)
                        Text(Formatters.dateTime.string(from: log.timestamp)).font(.subheadline)
                        Spacer()
                        Text(log.source).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(log.message).font(.body)
                        .foregroundStyle(log.success ? Color.primary : Color.red)
                    Text(log.rawInput).font(.caption).foregroundStyle(.secondary)
                }
            }
            .overlay {
                if logs.isEmpty {
                    ContentUnavailableView("No log entries", systemImage: "ladybug")
                }
            }
            .navigationTitle("Debug log")
        }
    }
}
