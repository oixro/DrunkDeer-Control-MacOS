import Foundation

/// FIFO queue running async operations one after another on the main actor.
@MainActor
public final class SerialTaskQueue {
    private var tail: Task<Void, Never>?
    private var pending = 0

    public init() {}

    public func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = tail
        pending += 1
        tail = Task { @MainActor in
            await previous?.value
            await operation()
            self.pending -= 1
        }
    }

    /// Waits until every operation enqueued so far (and anything they enqueue) has finished.
    public func drain() async {
        while pending > 0, let current = tail {
            await current.value
        }
    }
}
