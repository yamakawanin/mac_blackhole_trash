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

    static func normalizedMass(
        totalBytes: Int64,
        referenceMaximumBytes: Int64 = referenceMaximumBytes
    ) -> Float {
        let numerator = log2(Double(max(0, totalBytes)) + 1)
        let denominator = log2(Double(max(1, referenceMaximumBytes)) + 1)
        return Float(min(max(numerator / denominator, 0), 1))
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }
}

