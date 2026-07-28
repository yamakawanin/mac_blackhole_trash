import Foundation

struct SmoothNoiseGenerator: Sendable {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9e3779b97f4a7c15 : seed
    }

    mutating func signedUnit() -> Double {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        let value = state &* 0x2545f4914f6cdd1d
        let unit = Double(value >> 11) / Double(UInt64(1) << 53)
        return unit * 2 - 1
    }

    mutating func direction() -> CGVector {
        let angle = (signedUnit() + 1) * .pi
        return CGVector(dx: cos(angle), dy: sin(angle))
    }
}
