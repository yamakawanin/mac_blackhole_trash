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
    func title(language: AppLanguage) -> String {
        switch (self, language) {
        case (.low, .english): "Low power"
        case (.low, .simplifiedChinese): "低占用"
        case (.medium, .english): "Balanced"
        case (.medium, .simplifiedChinese): "均衡"
        case (.high, .english): "High quality"
        case (.high, .simplifiedChinese): "高画质"
        case (.ultra, .english): "Ultra"
        case (.ultra, .simplifiedChinese): "极致"
        case (.originalGhosttyMatch, .english): "Original Ghostty match"
        case (.originalGhosttyMatch, .simplifiedChinese): "Ghostty 原版精度"
        }
    }
    var preferredFramesPerSecond: Int {
        switch self {
        case .low: 30
        case .medium: 45
        case .high, .originalGhosttyMatch: 60
        case .ultra: 120
        }
    }
    var geodesicSteps: UInt32 {
        switch self {
        case .low: 64
        case .medium: 128
        case .high: 256
        case .ultra: 384
        case .originalGhosttyMatch: 512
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
