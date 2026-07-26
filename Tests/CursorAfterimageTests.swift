import XCTest
@testable import BlackHoleTrash

final class CursorAfterimageTests: XCTestCase {
    func testInstanceBoundAndReduceMotion() {
        XCTAssertEqual(CursorAfterimageModel.maxInstances, 3)
        XCTAssertTrue(
            CursorAfterimageModel.isActive(
                influence: 0.2, enabled: true, reduceMotion: false
            )
        )
        XCTAssertFalse(
            CursorAfterimageModel.isActive(
                influence: 0.2, enabled: true, reduceMotion: true
            )
        )
        XCTAssertFalse(
            CursorAfterimageModel.isActive(
                influence: 0, enabled: true, reduceMotion: false
            )
        )
    }

    func testInfluenceEntryExitAndCancellation() {
        let tracker = PointerInteractionTracker()
        tracker.update(
            position: CGPoint(x: 50, y: 50),
            center: CGPoint(x: 50, y: 50),
            radius: 100,
            external: true
        )
        XCTAssertGreaterThan(tracker.sample.influence, 0)
        XCTAssertTrue(tracker.sample.externalDragActive)
        tracker.cancel()
        XCTAssertEqual(tracker.sample.influence, 0)
        XCTAssertFalse(tracker.sample.externalDragActive)
    }
}

