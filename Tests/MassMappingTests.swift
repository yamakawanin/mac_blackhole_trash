import XCTest
@testable import BlackHoleTrash

final class MassMappingTests: XCTestCase {
    func testMassIsClampedAndMonotonic() {
        XCTAssertEqual(TrashStatistics.normalizedMass(totalBytes: 0), 0)
        XCTAssertEqual(
            TrashStatistics.normalizedMass(totalBytes: 100_000_000_000),
            1,
            accuracy: 0.0001
        )
        XCTAssertLessThan(
            TrashStatistics.normalizedMass(totalBytes: 10_000_000),
            TrashStatistics.normalizedMass(totalBytes: 1_000_000_000)
        )
    }

    func testRealEmptyTrashRetainsVisibleIdleDropTargetMass() {
        XCTAssertEqual(
            TrashStatistics.visibleIdleMass(totalBytes: 0),
            TrashStatistics.minimumIdleMass
        )
        XCTAssertEqual(
            TrashStatistics.normalizedMass(totalBytes: 0),
            0
        )
    }
}
