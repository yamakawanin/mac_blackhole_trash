import Foundation

struct CursorOpticsState: Codable, Equatable, Sendable {
    static let delayBucketCount = 64

    var enabled = true
    var historyDuration: TimeInterval = 2
    var directSuppressionRadiusPixels: Float = 18
    var maximumDelay: TimeInterval = 1.6
}

struct CursorDelaySample {
    var positionAndVisibility = SIMD4<Float>(-10, -10, 0, 0)

    var position: SIMD2<Float> {
        SIMD2(positionAndVisibility.x, positionAndVisibility.y)
    }

    var age: Float { positionAndVisibility.z }
    var visibility: Float { positionAndVisibility.w }
}
