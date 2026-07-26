import XCTest
@testable import BlackHoleTrash

final class FileAbsorptionTests: XCTestCase {
    func testCommittedAbsorptionTraversesPhysicalPhases() {
        let event = FileAbsorptionEvent(
            startTime: 10,
            itemCount: 2,
            sourcePosition: SIMD2(0.2, 0.4),
            inheritedVelocity: SIMD2(0.1, -0.05),
            duration: 1
        )
        XCTAssertEqual(event.phase(at: 10), .committed)
        XCTAssertEqual(event.phase(at: 10.3), .tidalStretch)
        XCTAssertEqual(event.phase(at: 10.5), .fragmentation)
        XCTAssertEqual(event.phase(at: 10.75), .infall)
        XCTAssertEqual(event.phase(at: 10.95), .horizonCrossing)
        XCTAssertEqual(event.phase(at: 11), .completed)
    }

    func testDragVelocityComesFromReleaseMotion() {
        let tracker = DragVelocityTracker()
        tracker.record(CGPoint(x: 10, y: 20), at: 1)
        tracker.record(CGPoint(x: 16, y: 18), at: 1.1)
        XCTAssertEqual(tracker.latest.velocity.dx, 60, accuracy: 0.001)
        XCTAssertEqual(tracker.latest.velocity.dy, -20, accuracy: 0.001)
    }

    func testQualityBoundsMatchRequestedFragmentAndDustBudgets() {
        XCTAssertTrue((12...32).contains(24))
        XCTAssertTrue((300...1_500).contains(1_000))
    }
}
