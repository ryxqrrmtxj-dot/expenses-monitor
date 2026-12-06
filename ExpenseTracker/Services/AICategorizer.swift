import Foundation
import FoundationModels
import os

/// Fixed and Savings buffer are never card purchases, so they are not offered to the model.
@Generable
enum AICategoryChoice {
    case groceries
    case leisureAndEatingOut
    case householdAndOther
    case uncategorized
}

enum AICategorizer {
    private static let log = Logger(subsystem: "com.aminabbes.expensetracker", category: "AICategorizer")
    private nonisolated(unsafe) static var loggedUnavailable = false

    static let timeout: TimeInterval = 6

    static let instructions = """
    You classify German card-payment merchant names into exactly one spending category: \
    groceries, leisureAndEatingOut, householdAndOther or uncategorized. \
    Answer uncategorized if you are not sure.
    """

    /// Pure mapping: a real category, or nil for "uncategorized" (-> default).
    static func category(for choice: AICategoryChoice) -> Category? {
        switch choice {
        case .groceries: return .groceries
        case .leisureAndEatingOut: return .leisure
        case .householdAndOther: return .household
        case .uncategorized: return nil
        }
    }

    /// nil when available, otherwise a short reason.
    static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available: return nil
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return "device not eligible"
            case .appleIntelligenceNotEnabled: return "Apple Intelligence is turned off"
            case .modelNotReady: return "model not ready"
            @unknown default: return "unknown reason"
            }
        @unknown default: return "unknown reason"
        }
    }

    static var statusText: String {
        unavailableReason.map { "not available (\($0))" } ?? "available"
    }

    /// Hook for `Categorizer`. Returns nil if unavailable, unsure, slow (> 6 s) or on any error.
    static func categorize(_ normalized: String) async -> Category? {
        if let reason = unavailableReason {
            if !loggedUnavailable {
                loggedUnavailable = true
                log.info("Apple Intelligence unavailable: \(reason)")
            }
            return nil
        }
        return await withTimeout(seconds: timeout) { await classify(normalized) }
    }

    private static func classify(_ normalized: String) async -> Category? {
        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: "Merchant: \(normalized)", generating: AICategoryChoice.self)
            return category(for: response.content)
        } catch {
            return nil
        }
    }

    /// Races `operation` against a timer; nil on timeout.
    static func withTimeout<T: Sendable>(seconds: TimeInterval, operation: @escaping @Sendable () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
