import SwiftUI

struct ExpenseRow: View {
    let expense: Expense

    private var amountText: String {
        expense.amount < 0
            ? "+" + Formatters.currency(-expense.amount, code: expense.currency)
            : Formatters.currency(expense.amount, code: expense.currency)
    }

    private var dayText: String {
        expense.date.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US")))
    }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: expense.categoryValue)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.displayMerchant).font(.headline)
                Text(expense.categoryValue.rawValue).font(.subheadline).foregroundStyle(.secondary)
                Text(dayText).font(.caption).foregroundStyle(.secondary)
                if expense.needsReview {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle.fill")
                        Text("Needs review")
                    }
                    .font(.caption2.bold())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.orange.opacity(0.2), in: Capsule())
                    .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
            Text(amountText)
                .monospacedDigit()
                .foregroundStyle(expense.amount < 0 ? Color.green : Color.primary)
        }
        .accessibilityElement(children: .combine)
    }
}
