import XCTest
@testable import BlackHoleTrash

final class ProxyAnimationTests: XCTestCase {
    func testConsumptionBoundsDetailedIconsAndStaggersWithinTargetDuration() {
        let event = ConsumptionEvent(startTime: 10, totalItemCount: 400)

        XCTAssertEqual(event.detailedItemCount, 12)
        XCTAssertEqual(event.duration, 1.0, accuracy: 0.0001)
        XCTAssertEqual(event.progress(at: 9), 0)
        XCTAssertEqual(event.progress(at: 10 + event.duration / 2), 0.5, accuracy: 0.001)
        XCTAssertEqual(event.progress(at: 20), 1)
    }

    func testRoutineConsumptionUsesApproximatelyPointEightSeconds() {
        let event = ConsumptionEvent(startTime: 0, totalItemCount: 1)

        XCTAssertEqual(event.detailedItemCount, 1)
        XCTAssertEqual(event.duration, 0.8, accuracy: 0.0001)
    }

    func testFailedItemsUseBoundedEjectionInsteadOfConsumption() {
        let event = EjectionEvent(startTime: 20, itemCount: 100)

        XCTAssertEqual(event.detailedItemCount, 12)
        XCTAssertEqual(event.progress(at: 20), 0)
        XCTAssertEqual(event.progress(at: 20 + event.duration), 1)
    }
}
