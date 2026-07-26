import Foundation

struct SchwarzschildRayResult: Equatable {
    enum Status: Equatable {
        case escaped
        case captured
        case stepLimit
        case invalid
    }

    var sourceAngle: Double
    var impactParameter: Double
    var minimumRadius: Double
    var accumulatedAngle: Double
    var travelParameter: Double
    var orbitCount: Double
    var stepCount: Int
    var status: Status
}

enum SchwarzschildCursorRay {
    static let mass = 1.0
    static let horizonRadius = 2.0
    static let photonSphereRadius = 3.0
    static let criticalImpact = 3.0 * sqrt(3.0)

    /// CPU reference for the canonical null-orbit equation
    /// u'' = -u + 3u², where u = M/r and G = c = M = 1.
    static func integrate(
        impactParameter b: Double,
        step: Double = 0.0025,
        maximumSteps: Int = 20_000
    ) -> SchwarzschildRayResult {
        guard b.isFinite, b > 0, step > 0, maximumSteps > 0 else {
            return .init(
                sourceAngle: 0, impactParameter: b, minimumRadius: .infinity,
                accumulatedAngle: 0, travelParameter: 0, orbitCount: 0,
                stepCount: 0, status: .invalid
            )
        }
        var u = 1e-5
        var velocity = 1 / b
        var angle = 0.0
        var minimumRadius = 1 / u

        func acceleration(_ value: Double) -> Double {
            -value + 3 * value * value
        }

        for index in 0..<maximumSteps {
            // Classical RK4 on the first-order pair (u, du/dphi).
            let k1u = velocity
            let k1v = acceleration(u)
            let k2u = velocity + 0.5 * step * k1v
            let k2v = acceleration(u + 0.5 * step * k1u)
            let k3u = velocity + 0.5 * step * k2v
            let k3v = acceleration(u + 0.5 * step * k2u)
            let k4u = velocity + step * k3v
            let k4v = acceleration(u + step * k3u)
            u += step * (k1u + 2 * k2u + 2 * k3u + k4u) / 6
            velocity += step * (k1v + 2 * k2v + 2 * k3v + k4v) / 6
            angle += step

            guard u.isFinite, velocity.isFinite else {
                return result(.invalid, index + 1)
            }
            if u > 0 { minimumRadius = min(minimumRadius, 1 / u) }
            if u >= 1 / horizonRadius {
                return result(.captured, index + 1)
            }
            if angle > .pi / 2, u <= 0 {
                return result(.escaped, index + 1)
            }
        }
        return result(.stepLimit, maximumSteps)

        func result(
            _ status: SchwarzschildRayResult.Status,
            _ count: Int
        ) -> SchwarzschildRayResult {
            .init(
                sourceAngle: angle,
                impactParameter: b,
                minimumRadius: minimumRadius,
                accumulatedAngle: angle,
                travelParameter: angle * b,
                orbitCount: max(0, angle / (2 * .pi)),
                stepCount: count,
                status: status
            )
        }
    }

    static func firstIntegral(u: Double, derivative: Double) -> Double {
        derivative * derivative + u * u - 2 * u * u * u
    }
}
