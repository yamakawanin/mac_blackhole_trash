import Foundation

enum BlackHoleMotionState: String, Codable, CaseIterable, Sendable {
    case idleWandering
    case userDragging
    case fileApproaching
    case fileHovering
    case absorbing
    case locked
    case returningToIdle
}

enum MovementSpeedPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case slow
    case natural
    case lively

    var id: String { rawValue }

    var pointsPerSecond: Double {
        switch self {
        case .slow: 8
        case .natural: 15
        case .lively: 24
        }
    }
}
