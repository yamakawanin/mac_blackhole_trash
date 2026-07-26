import Foundation
import simd

enum UnifiedLensingModel {
    static let criticalImpact: Float = 2.5980762

    static func influenceFalloff(distance: Float, support: Float) -> Float {
        let x = min(max(1 - distance / max(support, 0.0001), 0), 1)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    static func eventHorizonOccludes(worldImpact: Float) -> Bool {
        worldImpact < criticalImpact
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

