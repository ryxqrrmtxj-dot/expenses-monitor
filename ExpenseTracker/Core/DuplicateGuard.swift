import Foundation

enum DuplicateGuard {
    static let window: TimeInterval = 60

    static func isDuplicate(
        merchantNormalized: String,
        amount: Decimal,
        at now: Date,
        recent: [(merchantNormalized: String, amount: Decimal, createdAt: Date)]
    ) -> Bool {
        recent.contains {
            $0.merchantNormalized == merchantNormalized
                && $0.amount == amount
                && abs(now.timeIntervalSince($0.createdAt)) <= window
        }
    }
}
