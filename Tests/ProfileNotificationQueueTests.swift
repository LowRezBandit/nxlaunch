import Foundation
@testable import nxLaunchCore
import Testing

@Suite("ProfileNotificationQueue")
struct ProfileNotificationQueueTests {
    @Test("First notification presents immediately, subsequent items queue FIFO")
    func fifoQueueOrder() {
        var queue = ProfileNotificationQueue()
        let first = ProfilePillNotification(content: .message(text: "First", symbol: nil, style: .info), duration: 2.0)
        let second = ProfilePillNotification(content: .message(text: "Second", symbol: "checkmark", style: .success), duration: 2.0)
        let third = ProfilePillNotification(content: .message(text: "Third", symbol: nil, style: .error), duration: 2.0)

        #expect(queue.enqueue(first) == .present(first))
        #expect(queue.isExpanded)
        #expect(queue.enqueue(second) == .queued)
        #expect(queue.enqueue(third) == .queued)

        #expect(queue.advance() == second)
        #expect(queue.isExpanded)
        #expect(queue.advance() == third)
        #expect(queue.isExpanded)
        #expect(queue.advance() == nil)
        #expect(!queue.isExpanded)
    }

    @Test("Scanning presents when idle, deduplicates, and collapses when stopped")
    func scanningLifecycle() {
        var queue = ProfileNotificationQueue()
        if case let .present(item) = queue.setScanning(true) {
            #expect(item.isScanning)
            #expect(item.duration == nil)
        } else {
            Issue.record("Expected scanning to present immediately when idle")
        }

        #expect(queue.setScanning(true) == .unchanged)
        #expect(queue.hasScanning)
        #expect(queue.setScanning(false) == .collapse)
        #expect(!queue.isExpanded)
        #expect(!queue.hasScanning)
    }

    @Test("Stopping scanning while another notification is active removes queued scan")
    func scanningQueuedBehindMessage() {
        var queue = ProfileNotificationQueue()
        let msg = ProfilePillNotification(content: .message(text: "Connected", symbol: "gamecontroller.fill", style: .success), duration: 2.6)
        #expect(queue.enqueue(msg) == .present(msg))
        #expect(queue.setScanning(true) == .queued)
        #expect(queue.hasScanning)

        #expect(queue.setScanning(false) == .unchanged)
        #expect(!queue.hasScanning)
        #expect(queue.advance() == nil)
    }

    @Test("Stopping active scan advances directly into queued notification without collapsing")
    func scanningAdvancesIntoQueuedMessage() {
        var queue = ProfileNotificationQueue()
        #expect(ifScanningPresent(queue.setScanning(true)))
        let result = ProfilePillNotification(content: .message(text: "+2 games found", symbol: "plus.circle.fill", style: .success), duration: 2.6)
        #expect(queue.enqueue(result) == .queued)

        #expect(queue.setScanning(false) == .advance(result))
        #expect(queue.current == result)
        #expect(queue.isExpanded)
    }

    @Test("clearAll resets current and pending notifications")
    func clearAllResetsQueue() {
        var queue = ProfileNotificationQueue()
        let first = ProfilePillNotification(content: .message(text: "A", symbol: nil, style: .info), duration: 2.0)
        let second = ProfilePillNotification(content: .message(text: "B", symbol: nil, style: .info), duration: 2.0)
        #expect(queue.enqueue(first) == .present(first))
        #expect(queue.enqueue(second) == .queued)

        let cleared = queue.clearAll()
        #expect(cleared)
        #expect(!queue.isExpanded)
        #expect(queue.current == nil)
        #expect(queue.pending.isEmpty)
        let clearedAgain = queue.clearAll()
        #expect(!clearedAgain)
    }

    @Test("Duplicate active notification resets timer instead of queueing")
    func duplicateActiveNotificationResetsTimer() {
        var queue = ProfileNotificationQueue()
        let first = ProfilePillNotification(
            content: .message(text: "Controller 1 connected", symbol: "gamecontroller.fill", style: .success),
            duration: 2.6
        )
        let second = ProfilePillNotification(
            content: .message(text: "Controller 1 connected", symbol: "gamecontroller.fill", style: .success),
            duration: 2.6
        )
        #expect(queue.enqueue(first) == .present(first))
        #expect(queue.enqueue(second) == .resetTimer(second))
        #expect(queue.pending.isEmpty)
    }

    @Test("Consecutive duplicate queued notification is ignored")
    func duplicateQueuedNotificationIgnored() {
        var queue = ProfileNotificationQueue()
        let first = ProfilePillNotification(content: .message(text: "A", symbol: nil, style: .info), duration: 2.0)
        let second = ProfilePillNotification(content: .message(text: "B", symbol: nil, style: .info), duration: 2.0)
        let dupB = ProfilePillNotification(content: .message(text: "B", symbol: nil, style: .info), duration: 2.0)
        #expect(queue.enqueue(first) == .present(first))
        #expect(queue.enqueue(second) == .queued)
        #expect(queue.enqueue(dupB) == .ignored)
        #expect(queue.pending.count == 1)
    }

    @Test("Queue caps pending items and preserves error notifications over info items")
    func queueCapPreservesErrors() {
        var queue = ProfileNotificationQueue()
        let active = ProfilePillNotification(content: .message(text: "Active", symbol: nil, style: .info), duration: 2.0)
        #expect(queue.enqueue(active) == .present(active))
        for index in 1 ... ProfileNotificationQueue.maxPendingCount {
            let item = ProfilePillNotification(
                content: .message(text: "Info \(index)", symbol: nil, style: .info),
                duration: 2.0
            )
            #expect(queue.enqueue(item) == .queued)
        }
        let errorItem = ProfilePillNotification(
            content: .message(text: "Backup failed", symbol: "exclamationmark.triangle.fill", style: .error),
            duration: 3.4
        )
        #expect(queue.enqueue(errorItem) == .queued)
        #expect(queue.pending.count == ProfileNotificationQueue.maxPendingCount)
        #expect(queue.pending.contains(errorItem))
        #expect(!queue.pending.contains { $0.content == .message(text: "Info 1", symbol: nil, style: .info) })
    }

    private func ifScanningPresent(_ result: ProfileNotificationQueue.ScanningResult) -> Bool {
        if case let .present(item) = result {
            return item.isScanning
        }
        return false
    }
}
