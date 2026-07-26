import Foundation
import simd

enum FileAbsorptionPhase: UInt32, CaseIterable, Sendable {
    case preview
    case committed
    case capture
    case tidalStretch
    case fragmentation
    case infall
    case horizonCrossing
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

    func progress(at time: TimeInterval) -> Float {
        Float(min(max((time - startTime) / max(duration, 0.01), 0), 1))
    }

    func phase(at time: TimeInterval) -> FileAbsorptionPhase {
        let p = progress(at: time)
        return switch p {
        case ..<0.08: .committed
        case ..<0.22: .capture
        case ..<0.42: .tidalStretch
        case ..<0.62: .fragmentation
        case ..<0.86: .infall
        case ..<1: .horizonCrossing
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
    var padding = SIMD2<UInt32>(repeating: 0)
}
