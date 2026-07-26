import CoreGraphics
import Foundation

final class CursorHistoryManager {
    struct Sample: Equatable {
        var timestamp: TimeInterval
        var position: CGPoint
        var visible: Bool
    }

    private let capacity: Int
    private let duration: TimeInterval
    private var storage: [Sample]
    private var head = 0
    private var count = 0

    init(duration: TimeInterval = 2, maximumSampleRate: Double = 120) {
        self.duration = max(duration, 0.1)
        capacity = max(2, Int(ceil(self.duration * maximumSampleRate)))
        storage = Array(
            repeating: Sample(timestamp: 0, position: .zero, visible: false),
            count: capacity
        )
    }

    func record(position: CGPoint?, at timestamp: TimeInterval) {
        let sample = Sample(
            timestamp: timestamp,
            position: position ?? .zero,
            visible: position != nil
        )
        if count > 0 {
            let newestIndex = (head - 1 + capacity) % capacity
            let newest = storage[newestIndex]
            guard timestamp > newest.timestamp else { return }
        }
        storage[head] = sample
        head = (head + 1) % capacity
        count = min(count + 1, capacity)
    }

    func sample(at timestamp: TimeInterval) -> Sample? {
        let values = chronologicalSamples()
        guard let first = values.first, let last = values.last else { return nil }
        if timestamp <= first.timestamp { return first }
        if timestamp >= last.timestamp { return last }

        var low = 0
        var high = values.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if values[middle].timestamp <= timestamp { low = middle }
            else { high = middle }
        }
        let a = values[low]
        let b = values[high]
        let span = max(b.timestamp - a.timestamp, 1e-9)
        let t = CGFloat((timestamp - a.timestamp) / span)
        return Sample(
            timestamp: timestamp,
            position: CGPoint(
                x: a.position.x + (b.position.x - a.position.x) * t,
                y: a.position.y + (b.position.y - a.position.y) * t
            ),
            visible: a.visible && b.visible
        )
    }

    func delayTable(
        now: TimeInterval,
        bucketCount: Int = CursorOpticsState.delayBucketCount,
        maximumDelay: TimeInterval = 1.6
    ) -> [CursorDelaySample] {
        let buckets = max(bucketCount, 2)
        return (0..<buckets).map { index in
            let age = maximumDelay * Double(index) / Double(buckets - 1)
            guard let value = sample(at: now - age), value.visible else {
                return CursorDelaySample(
                    positionAndVisibility: SIMD4(-10, -10, Float(age), 0)
                )
            }
            return CursorDelaySample(
                positionAndVisibility: SIMD4(
                    Float(value.position.x),
                    Float(value.position.y),
                    Float(age),
                    1
                )
            )
        }
    }

    private func chronologicalSamples() -> [Sample] {
        guard count > 0 else { return [] }
        let start = (head - count + capacity) % capacity
        return (0..<count).map { storage[(start + $0) % capacity] }
    }
}
