import Foundation

/// Bounded, coalescing queue for thread-safe input events from `CGEventTap` or tests.
/// Coalesces consecutive `.mouseMoved` events and prioritizes preserving discrete actions
/// (clicks, scroll, drag, meow) over high-frequency cursor movement events when full.
public struct CatInputEventQueue: Sendable, Equatable {
    public let capacity: Int
    public private(set) var events: [CatInputEvent] = []
    public private(set) var droppedDiscreteEventCount: Int = 0
    public private(set) var coalescedMoveCount: Int = 0

    public init(capacity: Int = 128) {
        self.capacity = max(4, capacity)
    }

    public mutating func enqueue(_ event: CatInputEvent) {
        if event == .mouseMoved, events.last == .mouseMoved {
            coalescedMoveCount += 1
            return
        }

        if events.count >= capacity {
            if event == .mouseMoved {
                if let moveIdx = events.firstIndex(of: .mouseMoved) {
                    events.remove(at: moveIdx)
                    coalescedMoveCount += 1
                } else {
                    coalescedMoveCount += 1
                    return
                }
            } else if let moveIdx = events.firstIndex(of: .mouseMoved) {
                events.remove(at: moveIdx)
                coalescedMoveCount += 1
            } else {
                events.removeFirst()
                droppedDiscreteEventCount += 1
            }
        }

        events.append(event)
    }

    public mutating func drain() -> [CatInputEvent] {
        guard !events.isEmpty else { return [] }
        let drained = events
        events.removeAll(keepingCapacity: true)
        return drained
    }
}
