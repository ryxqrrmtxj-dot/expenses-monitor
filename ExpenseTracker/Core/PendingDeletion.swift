import Foundation
import Observation

/// Delete-with-undo state machine. The item is hidden immediately, the toast stays `toastDuration`,
/// fades out, and only then is `commit` called. Scheduling is injectable for tests.
@MainActor
@Observable
final class PendingDeletion<Item: Identifiable> {
    /// Runs `action` after `delay` seconds; returns a cancel closure.
    typealias Scheduler = @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> (@MainActor () -> Void)

    static var defaultScheduler: Scheduler {
        { delay, action in
            let task = Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                action()
            }
            return { task.cancel() }
        }
    }

    let toastDuration: TimeInterval
    let fadeDuration: TimeInterval
    @ObservationIgnored private let schedule: Scheduler
    @ObservationIgnored var commit: (Item) -> Void = { _ in }
    @ObservationIgnored private var cancels: [@MainActor () -> Void] = []

    private(set) var pending: Item?
    private(set) var toastVisible = false

    var hiddenID: Item.ID? { pending?.id }

    init(toastDuration: TimeInterval = 1.5, fadeDuration: TimeInterval = 0.3, scheduler: Scheduler? = nil) {
        self.toastDuration = toastDuration
        self.fadeDuration = fadeDuration
        self.schedule = scheduler ?? Self.defaultScheduler
    }

    func delete(_ item: Item) {
        flush()
        pending = item
        toastVisible = true
        cancels = [
            schedule(toastDuration) { [weak self] in self?.toastVisible = false },
            schedule(toastDuration + fadeDuration) { [weak self] in self?.flush() },
        ]
    }

    func undo() {
        cancelScheduled()
        pending = nil
        toastVisible = false
    }

    /// Commits any pending deletion now (second delete, app backgrounded, view disappeared).
    func flush() {
        cancelScheduled()
        toastVisible = false
        guard let item = pending else { return }
        pending = nil
        commit(item)
    }

    private func cancelScheduled() {
        cancels.forEach { $0() }
        cancels = []
    }
}
