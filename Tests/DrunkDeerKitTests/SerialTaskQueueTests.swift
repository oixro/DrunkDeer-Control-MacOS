import Foundation
import Testing
@testable import DrunkDeerKit

@MainActor
@Suite struct SerialTaskQueueTests {
    @Test func operationsRunSeriallyInOrder() async {
        let queue = SerialTaskQueue()
        var order: [String] = []
        queue.enqueue {
            try? await Task.sleep(nanoseconds: 60_000_000)
            order.append("a1")
        }
        queue.enqueue {
            order.append("b")
        }
        queue.enqueue {
            try? await Task.sleep(nanoseconds: 10_000_000)
            order.append("c")
        }
        await queue.drain()
        #expect(order == ["a1", "b", "c"])
    }

    @Test func enqueueWhileRunningPreservesOrder() async {
        let queue = SerialTaskQueue()
        var order: [String] = []
        queue.enqueue {
            try? await Task.sleep(nanoseconds: 40_000_000)
            order.append("first")
        }
        queue.enqueue {
            order.append("second")
            queue.enqueue { order.append("fourth") }
        }
        queue.enqueue { order.append("third") }
        await queue.drain()
        await queue.drain()
        #expect(order == ["first", "second", "third", "fourth"])
    }
}
