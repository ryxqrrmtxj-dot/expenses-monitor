import SwiftUI

extension Category {
    /// Safe lookup for the stored category string.
    static func from(_ raw: String) -> Category { Category(rawValue: raw) ?? .uncategorized }

    var symbol: String {
        switch self {
        case .fixed: return "house.fill"
        case .groceries: return "cart.fill"
        case .leisure: return "fork.knife"
        case .household: return "sofa.fill"
        case .savingsBuffer: return "leaf.fill"
        case .uncategorized: return "questionmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .fixed: return .indigo
        case .groceries: return .teal
        case .leisure: return .pink
        case .household: return .brown
        case .savingsBuffer: return .blue
        case .uncategorized: return .gray
        }
    }
}

extension Expense {
    var categoryValue: Category { Category.from(category) }
}

/// White symbol in a filled, tinted circle.
struct CategoryIcon: View {
    let category: Category
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 32

    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(category.tint, in: Circle())
            .accessibilityHidden(true)
    }
}
