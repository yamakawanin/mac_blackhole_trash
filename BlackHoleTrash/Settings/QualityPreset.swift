import Foundation

enum QualityPreset: String, CaseIterable, Identifiable, Codable {
    case low, medium, high, ultra, originalGhosttyMatch
    var id: String { rawValue }
    var title: String {
        switch self {
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .ultra: "Ultra"
        case .originalGhosttyMatch: "Original Ghostty Match"
        }
    }
    var geodesicSteps: UInt32 {
        switch self {
        case .low: 20
        case .medium: 32
        case .high: 48
        case .ultra: 72
        case .originalGhosttyMatch: 48
        }
    }
    var renderScale: Float {
        switch self {
        case .low: 0.55
        case .medium: 0.72
        case .high, .originalGhosttyMatch: 1
        case .ultra: 1.25
        }
    }
}

