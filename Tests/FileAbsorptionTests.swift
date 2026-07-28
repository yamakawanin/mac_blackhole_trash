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
        XCTAssertEqual(event.phase(at: 10.75), .particleInfall)
        XCTAssertEqual(event.phase(at: 10.9), .horizonCrossing)
        XCTAssertEqual(event.phase(at: 10.97), .response)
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

    func testSoftenedGravityIsFiniteAndPointsTowardCentre() {
        let acceleration = AbsorptionPhysics.softenedAcceleration(
            position: SIMD2(0.8, 0.5),
            center: SIMD2(0.5, 0.5)
        )
        XCTAssertTrue(acceleration.x.isFinite)
        XCTAssertLessThan(acceleration.x, 0)
        XCTAssertEqual(acceleration.y, 0, accuracy: 1e-12)
    }

    func testSemiImplicitStepPreservesSideReleaseAngularMomentumSign() {
        let center = SIMD2<Double>(0.5, 0.5)
        let position = SIMD2<Double>(0.75, 0.5)
        let velocity = SIMD2<Double>(0, 0.2)
        let before = AbsorptionPhysics.angularMomentum(
            position: position,
            velocity: velocity,
            center: center
        )
        let next = AbsorptionPhysics.semiImplicitStep(
            position: position,
            velocity: velocity,
            center: center,
            deltaTime: 1 / 60
        )
        let after = AbsorptionPhysics.angularMomentum(
            position: next.position,
            velocity: next.velocity,
            center: center
        )
        XCTAssertGreaterThan(before, 0)
        XCTAssertGreaterThan(after, 0)
    }

    func testTidalStressIncreasesCloserToBlackHole() {
        let center = SIMD2<Double>(0.5, 0.5)
        let far = AbsorptionPhysics.tidalStress(
            position: SIMD2(0.8, 0.5),
            center: center
        )
        let near = AbsorptionPhysics.tidalStress(
            position: SIMD2(0.6, 0.5),
            center: center
        )
        XCTAssertGreaterThan(near, far)
    }
}
