import Foundation
import simd

enum FileAbsorptionPhase: UInt32, CaseIterable, Sendable {
    case preview
    case pendingTransaction
    case committed
    case capture
    case tidalStretch
    case fragmentation
    case particleInfall
    case horizonCrossing
    case response
    case completed
    case rejected
}

struct FileAbsorptionEvent: Sendable {
    var transactionID = UUID()
    var startTime: TimeInterval
    var itemCount: Int
    var sourcePosition: SIMD2<Float>
    var inheritedVelocity: SIMD2<Float>
    var duration: TimeInterval

    var generation: UInt32 {
        var hasher = Hasher()
        hasher.combine(transactionID)
        return UInt32(truncatingIfNeeded: hasher.finalize())
    }

    func progress(at time: TimeInterval) -> Float {
        Float(min(max((time - startTime) / max(duration, 0.01), 0), 1))
    }

    func phase(at time: TimeInterval) -> FileAbsorptionPhase {
        let p = progress(at: time)
        return switch p {
        case ..<0.06: .committed
        case ..<0.18: .capture
        case ..<0.38: .tidalStretch
        case ..<0.60: .fragmentation
        case ..<0.84: .particleInfall
        case ..<0.94: .horizonCrossing
        case ..<1: .response
        default: .completed
        }
    }
}

struct FileAbsorptionUniforms {
    var sourcePosition = SIMD2<Float>(0.5, 0.5)
    var inheritedVelocity = SIMD2<Float>(repeating: 0)
    var progress: Float = -1
    var itemCount: UInt32 = 0
    var fragmentsPerItem: UInt32 = 24
    var fineParticleCount: UInt32 = 600
    var phase: UInt32 = FileAbsorptionPhase.preview.rawValue
    var reduceMotion: UInt32 = 0
    var captureStrength: Float = 1
    var tidalStrength: Float = 1
    var fragmentationAmount: Float = 1
    var redshiftStrength: Float = 1
    var timeSlowingStrength: Float = 1
    var responseStrength: Float = 1
    var horizonRadius: Float = 0.025
    var debugMode: UInt32 = 0
    var generation: UInt32 = 0
}
