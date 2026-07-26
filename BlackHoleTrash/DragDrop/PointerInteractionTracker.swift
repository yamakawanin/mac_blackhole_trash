import CoreGraphics
import Foundation

struct PointerSample: Sendable {
    var current: CGPoint = .zero
    var previous: CGPoint = .zero
    var velocity: CGVector = .zero
    var echo0: CGPoint = .zero
    var echo1: CGPoint = .zero
    var echo2: CGPoint = .zero
    var influence: CGFloat = 0
    var changedAt: TimeInterval = 0
    var externalDragActive = false
}

final class PointerInteractionTracker {
    private(set) var sample = PointerSample()
    // Fixed storage: no array growth and no allocation per pointer event.
    private var ring0 = CGPoint.zero
    private var ring1 = CGPoint.zero
    private var ring2 = CGPoint.zero

    func update(position: CGPoint, center: CGPoint, radius: CGFloat, external: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = max(now - sample.changedAt, 1.0 / 240.0)
        let previous = sample.current
        let distance = hypot(position.x - center.x, position.y - center.y)
        let x = max(0, min(1, 1 - distance / max(radius, 1)))
        ring2 = ring1
        ring1 = ring0
        ring0 = position
        sample = PointerSample(
            current: position,
            previous: previous,
            velocity: CGVector(
                dx: (position.x - previous.x) / dt,
                dy: (position.y - previous.y) / dt
            ),
            echo0: ring0,
            echo1: ring1,
            echo2: ring2,
            influence: x * x * (3 - 2 * x),
            changedAt: now,
            externalDragActive: external
        )
    }

    func cancel() {
        sample.influence = 0
        sample.externalDragActive = false
        sample.changedAt = ProcessInfo.processInfo.systemUptime
    }
}
