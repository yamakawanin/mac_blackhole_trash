import CoreGraphics
import Foundation

struct DragReleaseKinematics: Sendable, Equatable {
    var position: CGPoint
    var velocity: CGVector
    var timestamp: TimeInterval
}

final class DragVelocityTracker {
    private var previous: (CGPoint, TimeInterval)?
    private(set) var latest = DragReleaseKinematics(
        position: .zero,
        velocity: .zero,
        timestamp: 0
    )

    func record(_ position: CGPoint, at time: TimeInterval) {
        var velocity = latest.velocity
        if let previous {
            let dt = max(time - previous.1, 1 / 240)
            velocity = CGVector(
                dx: (position.x - previous.0.x) / dt,
                dy: (position.y - previous.0.y) / dt
            )
        }
        latest = DragReleaseKinematics(
            position: position,
            velocity: velocity,
            timestamp: time
        )
        previous = (position, time)
    }

    func reset() {
        previous = nil
        latest = .init(position: .zero, velocity: .zero, timestamp: 0)
    }
}
