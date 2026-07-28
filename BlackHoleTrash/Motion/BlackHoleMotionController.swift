import CoreGraphics
import Foundation

struct BlackHoleMotionSnapshot: Sendable {
    var logicalCenter: CGPoint
    var velocity: CGVector
    var desiredVelocity: CGVector
    var boundaryForce: CGVector
    var interactionMultiplier: CGFloat
    var state: BlackHoleMotionState
    var absorptionAnchor: CGPoint?
}

final class BlackHoleMotionController {
    private(set) var logicalCenter: CGPoint
    private(set) var velocity = CGVector.zero
    private(set) var desiredVelocity = CGVector.zero
    private(set) var state: BlackHoleMotionState = .returningToIdle
    private(set) var absorptionAnchor: CGPoint?

    private var noise: SmoothNoiseGenerator
    private var direction = CGVector(dx: 1, dy: 0)
    private var nextDirectionChange: TimeInterval = 0
    private var lastUpdate: TimeInterval?
    private var returnStarted: TimeInterval?

    init(center: CGPoint, seed: UInt64) {
        logicalCenter = center
        noise = SmoothNoiseGenerator(seed: seed)
    }

    func beginUserDrag() {
        state = .userDragging
        absorptionAnchor = nil
        velocity = .zero
        desiredVelocity = .zero
        lastUpdate = nil
    }

    func setUserDraggedCenter(_ center: CGPoint) {
        logicalCenter = center
    }

    func finishUserDrag(at time: TimeInterval) {
        state = .returningToIdle
        returnStarted = time
        lastUpdate = time
    }

    func beginAbsorption() {
        absorptionAnchor = logicalCenter
        logicalCenter = absorptionAnchor ?? logicalCenter
        velocity = .zero
        desiredVelocity = .zero
        state = .absorbing
    }

    func finishAbsorption(at time: TimeInterval) {
        absorptionAnchor = nil
        state = .returningToIdle
        returnStarted = time
        lastUpdate = time
    }

    func update(
        at time: TimeInterval,
        safeRegion: CGRect,
        enabled: Bool,
        positionLocked: Bool,
        speed: Double,
        externalDragPosition: CGPoint?,
        dropRadius: CGFloat,
        isHovering: Bool
    ) -> BlackHoleMotionSnapshot {
        let rawDelta = lastUpdate.map { time - $0 } ?? 0
        lastUpdate = time
        let deltaTime = min(max(rawDelta, 0), 1.0 / 30.0)

        if positionLocked || !enabled {
            state = .locked
            velocity = .zero
            desiredVelocity = .zero
            return snapshot(boundaryForce: .zero, multiplier: 0)
        }
        if state == .userDragging {
            return snapshot(boundaryForce: .zero, multiplier: 0)
        }
        if let absorptionAnchor {
            state = .absorbing
            logicalCenter = absorptionAnchor
            velocity = .zero
            desiredVelocity = .zero
            return snapshot(boundaryForce: .zero, multiplier: 0)
        }

        if time >= nextDirectionChange {
            direction = noise.direction()
            nextDirectionChange = time + 6 + (noise.signedUnit() + 1) * 9.5
        }

        var interactionMultiplier: CGFloat = 1
        if let externalDragPosition {
            let distance = hypot(
                externalDragPosition.x - logicalCenter.x,
                externalDragPosition.y - logicalCenter.y
            )
            let holdRadius = dropRadius * 1.3
            let slowRadius = dropRadius * 2.6
            interactionMultiplier = Self.smoothstep(
                edge0: holdRadius,
                edge1: slowRadius,
                value: distance
            )
            state = isHovering || interactionMultiplier < 0.12
                ? .fileHovering : .fileApproaching
        } else if state == .fileApproaching || state == .fileHovering ||
                    state == .locked {
            state = .returningToIdle
            returnStarted = time
        }

        var resumeMultiplier: Double = 1
        if state == .returningToIdle {
            let elapsed = time - (returnStarted ?? time)
            resumeMultiplier = min(max(elapsed / 1.25, 0), 1)
            if resumeMultiplier >= 1 {
                state = .idleWandering
                returnStarted = nil
            }
        } else if externalDragPosition == nil {
            state = .idleWandering
        }

        let targetSpeed = min(max(speed, 0), 30) *
            Double(interactionMultiplier) * resumeMultiplier
        desiredVelocity = CGVector(
            dx: direction.dx * targetSpeed,
            dy: direction.dy * targetSpeed
        )
        let boundaryForce = Self.softBoundaryForce(
            center: logicalCenter,
            safeRegion: safeRegion,
            boundaryDistance: 90,
            strength: 42
        )
        let response = min(deltaTime * 1.8, 1)
        velocity.dx += (
            (desiredVelocity.dx - velocity.dx) * response +
            boundaryForce.dx * deltaTime
        )
        velocity.dy += (
            (desiredVelocity.dy - velocity.dy) * response +
            boundaryForce.dy * deltaTime
        )
        let stochasticScale = 1.1 * sqrt(deltaTime)
        velocity.dx += noise.signedUnit() * stochasticScale
        velocity.dy += noise.signedUnit() * stochasticScale
        let magnitude = hypot(velocity.dx, velocity.dy)
        if magnitude > 30 {
            velocity.dx *= 30 / magnitude
            velocity.dy *= 30 / magnitude
        }
        logicalCenter.x += velocity.dx * deltaTime
        logicalCenter.y += velocity.dy * deltaTime
        if !safeRegion.isEmpty {
            logicalCenter.x = min(
                max(logicalCenter.x, safeRegion.minX),
                safeRegion.maxX
            )
            logicalCenter.y = min(
                max(logicalCenter.y, safeRegion.minY),
                safeRegion.maxY
            )
        }
        return snapshot(
            boundaryForce: boundaryForce,
            multiplier: interactionMultiplier
        )
    }

    static func softBoundaryForce(
        center: CGPoint,
        safeRegion: CGRect,
        boundaryDistance: CGFloat,
        strength: CGFloat
    ) -> CGVector {
        guard !safeRegion.isEmpty, boundaryDistance > 0 else { return .zero }
        func inwardWeight(_ distance: CGFloat) -> CGFloat {
            let t = min(max(distance / boundaryDistance, 0), 1)
            let smooth = t * t * (3 - 2 * t)
            return pow(1 - smooth, 2)
        }
        let left = inwardWeight(center.x - safeRegion.minX)
        let right = inwardWeight(safeRegion.maxX - center.x)
        let bottom = inwardWeight(center.y - safeRegion.minY)
        let top = inwardWeight(safeRegion.maxY - center.y)
        return CGVector(
            dx: (left - right) * strength,
            dy: (bottom - top) * strength
        )
    }

    private func snapshot(
        boundaryForce: CGVector,
        multiplier: CGFloat
    ) -> BlackHoleMotionSnapshot {
        BlackHoleMotionSnapshot(
            logicalCenter: logicalCenter,
            velocity: velocity,
            desiredVelocity: desiredVelocity,
            boundaryForce: boundaryForce,
            interactionMultiplier: multiplier,
            state: state,
            absorptionAnchor: absorptionAnchor
        )
    }

    private static func smoothstep(
        edge0: CGFloat,
        edge1: CGFloat,
        value: CGFloat
    ) -> CGFloat {
        let width = max(edge1 - edge0, 1e-6)
        let t = min(max((value - edge0) / width, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
