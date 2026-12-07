import SwiftUI
import SwiftData

struct DebugLogView: View {
    @Environment(\.modelContext) private var context
    @State private var retryResult: String?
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
                .swipeActions(edge: .trailing) {
                    if !log.success && log.retryableInput != nil {
                        Button("Retry") { retry(log) }.tint(.blue)
                    }
                }
            }
            .overlay {
                if logs.isEmpty {
                    ContentUnavailableView("No log entries", systemImage: "ladybug")
                }
            }
            .navigationTitle("Debug log")
            .alert("Retry", isPresented: Binding(get: { retryResult != nil }, set: { if !$0 { retryResult = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(retryResult ?? "")
            }
        }
    }

    private func retry(_ log: IntentLog) {
        Task {
            do {
                switch try await ExpenseLogger(context: context).retry(log) {
                case .logged: retryResult = "Expense logged."
                case .duplicate: retryResult = "Ignored as duplicate."
                }
            } catch {
                retryResult = error.localizedDescription
            }
        }
    }
}
