import Foundation
import simd

@MainActor
final class FileAbsorptionController {
    private(set) var event: FileAbsorptionEvent?

    func commit(
        itemCount: Int,
        sourcePosition: SIMD2<Float>,
        inheritedVelocity: SIMD2<Float>,
        duration: TimeInterval
    ) -> FileAbsorptionEvent {
        let value = FileAbsorptionEvent(
            startTime: ProcessInfo.processInfo.systemUptime,
            itemCount: max(itemCount, 1),
            sourcePosition: sourcePosition,
            inheritedVelocity: inheritedVelocity,
            duration: duration
        )
        event = value
        return value
    }

    func reject() {
        event = nil
    }

    func clearIfCompleted(at time: TimeInterval) {
        guard let event, event.phase(at: time) == .completed else { return }
        self.event = nil
    }
}
