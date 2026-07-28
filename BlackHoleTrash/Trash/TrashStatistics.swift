import Foundation

struct TrashStatistics: Equatable, Sendable {
    var itemCount: Int
    var totalBytes: Int64
    var allocatedBytes: Int64
    var lastModification: Date?

    static let empty = TrashStatistics(
        itemCount: 0, totalBytes: 0, allocatedBytes: 0, lastModification: nil
    )
    static let referenceMaximumBytes: Int64 = 100_000_000_000
    static let minimumIdleMass: Float = 0.18

    static func normalizedMass(
        totalBytes: Int64,
        referenceMaximumBytes: Int64 = referenceMaximumBytes
    ) -> Float {
        let numerator = log2(Double(max(0, totalBytes)) + 1)
        let denominator = log2(Double(max(1, referenceMaximumBytes)) + 1)
        return Float(min(max(numerator / denominator, 0), 1))
    }

    /// The real application must retain a visible, clickable drop target even
    /// when Trash is empty or temporarily unreadable. The mathematical
    /// `normalizedMass` function remains exact at zero for renderer tests and
    /// the explicit Empty diagnostic mode.
    static func visibleIdleMass(totalBytes: Int64) -> Float {
        max(normalizedMass(totalBytes: totalBytes), minimumIdleMass)
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }
}
