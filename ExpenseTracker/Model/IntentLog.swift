import Foundation
import SwiftData

@Model
final class IntentLog {
    var id: UUID
    var timestamp: Date
    var source: String
    var rawInput: String
    var success: Bool
    var message: String

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        source: String,
        rawInput: String,
        success: Bool,
        message: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.source = source
        self.rawInput = rawInput
        self.success = success
        self.message = message
    }
}
