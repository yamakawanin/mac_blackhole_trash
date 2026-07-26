import XCTest
@testable import BlackHoleTrash

final class CursorOpticsTests: XCTestCase {
    func testHistoryInterpolatesAndBuildsFixedDelayTable() {
        let history = CursorHistoryManager(duration: 2, maximumSampleRate: 120)
        history.record(position: CGPoint(x: 0.2, y: 0.4), at: 10)
        history.record(position: CGPoint(x: 0.6, y: 0.8), at: 11)

        let middle = history.sample(at: 10.5)
        XCTAssertEqual(middle?.position.x ?? -1, 0.4, accuracy: 0.0001)
        XCTAssertEqual(middle?.position.y ?? -1, 0.6, accuracy: 0.0001)

        let table = history.delayTable(now: 11, bucketCount: 64, maximumDelay: 1)
        XCTAssertEqual(table.count, 64)
        XCTAssertEqual(table.first?.visibility, 1)
        XCTAssertEqual(table.last?.position.x ?? -1, 0.2, accuracy: 0.0001)
    }

    func testInvisibleSamplesDoNotWrapAcrossDisplays() {
        let history = CursorHistoryManager()
        history.record(position: CGPoint(x: 0.5, y: 0.5), at: 1)
        history.record(position: nil, at: 2)
        XCTAssertEqual(
            history.delayTable(now: 2).first?.visibility,
            0
        )
    }

    func testCanonicalSchwarzschildConstantsAndRayStatuses() {
        XCTAssertEqual(SchwarzschildCursorRay.horizonRadius, 2)
        XCTAssertEqual(SchwarzschildCursorRay.photonSphereRadius, 3)
        XCTAssertEqual(
            SchwarzschildCursorRay.criticalImpact,
            3 * sqrt(3),
            accuracy: 1e-12
        )
        XCTAssertEqual(
            SchwarzschildCursorRay.integrate(impactParameter: 4).status,
            .captured
        )
        XCTAssertEqual(
            SchwarzschildCursorRay.integrate(impactParameter: 8).status,
            .escaped
        )
    }

    func testFirstIntegralMatchesInitialImpactParameter() {
        let b = 8.0
        let value = SchwarzschildCursorRay.firstIntegral(
            u: 0,
            derivative: 1 / b
        )
        XCTAssertEqual(value, 1 / (b * b), accuracy: 1e-12)
    }
}
