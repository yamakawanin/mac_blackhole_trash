import Foundation
import simd

enum UnifiedLensingModel {
    // Canonical G = c = M = 1 Schwarzschild critical impact, 3√3 M.
    static let criticalImpact: Float = 5.1961524

    static func influenceFalloff(distance: Float, support: Float) -> Float {
        let x = min(max(1 - distance / max(support, 0.0001), 0), 1)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    static func eventHorizonOccludes(worldImpact: Float) -> Bool {
        worldImpact < criticalImpact
    }

    static func visualMassScale(
        normalizedMass: Float,
        collapseProgress: Float
    ) -> Float {
        var scale = 0.85 + (1.42 - 0.85) *
            min(max(normalizedMass, 0), 1)
        if collapseProgress > 0 {
            let t = min(max((collapseProgress - 0.2) / 0.8, 0), 1)
            let smooth = t * t * (3 - 2 * t)
            scale *= 1 + (0.18 - 1) * smooth
        }
        return scale
    }

    static func weakLensCoordinate(
        position: SIMD2<Float>,
        center: SIMD2<Float>,
        massScale: Float,
        support: Float
    ) -> SIMD2<Float> {
        let delta = position - center
        let distance = simd_length(delta)
        guard distance > 0.0001 else { return center }
        let falloff = influenceFalloff(distance: distance, support: support)
        return position - simd_normalize(delta) * (0.012 * massScale * falloff)
    }
}

enum CursorAfterimageModel {
    static let maxInstances = 3
    static func isActive(influence: Float, enabled: Bool, reduceMotion: Bool) -> Bool {
        enabled && !reduceMotion && influence > 0
    }
}
