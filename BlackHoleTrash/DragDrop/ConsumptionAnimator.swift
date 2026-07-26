import Foundation

struct ConsumptionEvent: Sendable {
    var startTime: TimeInterval
    var totalItemCount: Int
    var detailedItemCount: Int { min(totalItemCount, 12) }
    var duration: TimeInterval {
        min(1.0, 0.8 + Double(max(0, detailedItemCount - 1)) * 0.05)
    }

    var progress: Float {
        progress(at: ProcessInfo.processInfo.systemUptime)
    }

    func progress(at time: TimeInterval) -> Float {
        Float(min(max((time - startTime) / duration, 0), 1))
    }
}

struct EjectionEvent: Sendable {
    var startTime: TimeInterval
    var itemCount: Int
    let duration: TimeInterval = 0.55
    var detailedItemCount: Int { min(itemCount, 12) }

    var progress: Float {
        progress(at: ProcessInfo.processInfo.systemUptime)
    }

    func progress(at time: TimeInterval) -> Float {
        Float(min(max((time - startTime) / duration, 0), 1))
    }
}

@MainActor
final class ConsumptionAnimator {
    private(set) var event: ConsumptionEvent?

    func begin(itemCount: Int) {
        event = ConsumptionEvent(
            startTime: ProcessInfo.processInfo.systemUptime,
            totalItemCount: itemCount
        )
    }

    func clearIfFinished() {
        if let event, event.progress >= 1 { self.event = nil }
    }
}
