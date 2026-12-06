import Foundation
import SwiftData

@Model
final class LearnedMapping {
    @Attribute(.unique) var merchantKey: String
    var category: String
    var updatedAt: Date

    init(merchantKey: String, category: String, updatedAt: Date = Date()) {
        self.merchantKey = merchantKey
        self.category = category
        self.updatedAt = updatedAt
    }
}
