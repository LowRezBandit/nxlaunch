import Foundation

struct ProfilePillNotification: Equatable {
    enum Content: Equatable {
        case message(text: String, symbol: String?, style: ToastStyle)
        case profile(text: String, profile: PlayerProfile)
        case scanning

        var isError: Bool {
            if case let .message(_, _, style) = self, style == .error {
                return true
            }
            return false
        }

        var accessibilityMessage: String {
            switch self {
            case .scanning: "Scanning games"
            case let .message(text, _, _): text
            case let .profile(text, _): text
            }
        }
    }

    let id: UUID
    let content: Content
    let duration: TimeInterval?

    init(id: UUID = UUID(), content: Content, duration: TimeInterval?) {
        self.id = id
        self.content = content
        self.duration = duration
    }

    var isScanning: Bool {
        if case .scanning = content {
            return true
        }
        return false
    }
}

/// Pure FIFO notification queue controlling expansion, deduplication, capacity, and collapse.
struct ProfileNotificationQueue {
    enum EnqueueResult: Equatable {
        case present(ProfilePillNotification)
        case resetTimer(ProfilePillNotification)
        case queued
        case ignored
    }

    enum ScanningResult: Equatable {
        case present(ProfilePillNotification)
        case advance(ProfilePillNotification)
        case collapse
        case queued
        case unchanged
    }

    static let maxPendingCount = 6

    private(set) var current: ProfilePillNotification?
    private(set) var pending: [ProfilePillNotification] = []

    var isExpanded: Bool {
        current != nil
    }

    var hasScanning: Bool {
        current?.isScanning == true || pending.contains { $0.isScanning }
    }

    mutating func enqueue(_ item: ProfilePillNotification) -> EnqueueResult {
        if item.isScanning, hasScanning {
            return .ignored
        }
        if current == nil {
            current = item
            return .present(item)
        }
        if pending.isEmpty, current?.content == item.content {
            current = item
            return .resetTimer(item)
        }
        if pending.last?.content == item.content {
            return .ignored
        }
        if pending.count >= Self.maxPendingCount {
            if let dropIndex = pending.firstIndex(where: { !$0.content.isError && !$0.isScanning }) {
                pending.remove(at: dropIndex)
            } else if !item.content.isError {
                return .ignored
            } else {
                pending.removeFirst()
            }
        }
        pending.append(item)
        return .queued
    }

    mutating func setScanning(_ scanning: Bool) -> ScanningResult {
        if scanning {
            guard !hasScanning else { return .unchanged }
            let item = ProfilePillNotification(content: .scanning, duration: nil)
            if current == nil {
                current = item
                return .present(item)
            }
            pending.append(item)
            return .queued
        }

        pending.removeAll { $0.isScanning }
        guard current?.isScanning == true else { return .unchanged }
        if let next = advance() {
            return .advance(next)
        }
        return .collapse
    }

    mutating func advance() -> ProfilePillNotification? {
        guard !pending.isEmpty else {
            current = nil
            return nil
        }
        let next = pending.removeFirst()
        current = next
        return next
    }

    @discardableResult
    mutating func clearAll() -> Bool {
        let wasExpanded = current != nil
        current = nil
        pending.removeAll()
        return wasExpanded
    }
}
