import Foundation
import simd

enum AbsorptionPhysics {
    static func softenedAcceleration(
        position: SIMD2<Double>,
        center: SIMD2<Double>,
        strength: Double = 0.0012,
        softeningSquared: Double = 0.00042
    ) -> SIMD2<Double> {
        let delta = center - position
        let radiusSquared = max(
            simd_dot(delta, delta) + softeningSquared,
            1e-12
        )
        let inverseRadius = 1 / sqrt(radiusSquared)
        let value = delta * inverseRadius * inverseRadius * inverseRadius *
            max(strength, 0)
        return value.x.isFinite && value.y.isFinite ? value : .zero
    }

    static func semiImplicitStep(
        position: SIMD2<Double>,
        velocity: SIMD2<Double>,
        center: SIMD2<Double>,
        deltaTime: Double,
        strength: Double = 0.0012
    ) -> (position: SIMD2<Double>, velocity: SIMD2<Double>) {
        let dt = min(max(deltaTime, 0), 1 / 30)
        let nextVelocity = velocity + softenedAcceleration(
            position: position,
            center: center,
            strength: strength
        ) * dt
        return (position + nextVelocity * dt, nextVelocity)
    }

    static func angularMomentum(
        position: SIMD2<Double>,
        velocity: SIMD2<Double>,
        center: SIMD2<Double>
    ) -> Double {
        let radius = position - center
        return radius.x * velocity.y - radius.y * velocity.x
    }

    static func tidalStress(
        position: SIMD2<Double>,
        center: SIMD2<Double>,
        strength: Double = 0.0012,
        softeningSquared: Double = 0.00042
    ) -> Double {
        let delta = position - center
        let radiusSquared = simd_dot(delta, delta) + softeningSquared
        return 2 * max(strength, 0) /
            pow(max(radiusSquared, 1e-12), 1.5)
    }
}
