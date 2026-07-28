import XCTest
@testable import BlackHoleTrash

final class MotionTests: XCTestCase {
    func testSoftBoundaryForcePointsInwardWithoutPositionJump() {
        let region = CGRect(x: 100, y: 100, width: 800, height: 600)
        let left = BlackHoleMotionController.softBoundaryForce(
            center: CGPoint(x: 105, y: 400),
            safeRegion: region,
            boundaryDistance: 90,
            strength: 42
        )
        let right = BlackHoleMotionController.softBoundaryForce(
            center: CGPoint(x: 895, y: 400),
            safeRegion: region,
            boundaryDistance: 90,
            strength: 42
        )

        XCTAssertGreaterThan(left.dx, 0)
        XCTAssertLessThan(right.dx, 0)
        XCTAssertEqual(left.dy, 0, accuracy: 1e-9)
    }

    func testLockDisablesTranslation() {
        let controller = BlackHoleMotionController(
            center: CGPoint(x: 400, y: 300),
            seed: 7
        )
        let region = CGRect(x: 100, y: 100, width: 800, height: 600)

        _ = controller.update(
            at: 1,
            safeRegion: region,
            enabled: true,
            positionLocked: true,
            speed: 24,
            externalDragPosition: nil,
            dropRadius: 62,
            isHovering: false
        )
        let result = controller.update(
            at: 2,
            safeRegion: region,
            enabled: true,
            positionLocked: true,
            speed: 24,
            externalDragPosition: nil,
            dropRadius: 62,
            isHovering: false
        )

        XCTAssertEqual(result.logicalCenter, CGPoint(x: 400, y: 300))
        XCTAssertEqual(result.state, .locked)
        XCTAssertEqual(result.velocity, .zero)
    }

    func testFileApproachSlowsAndAbsorptionAnchors() {
        let controller = BlackHoleMotionController(
            center: CGPoint(x: 400, y: 300),
            seed: 11
        )
        let region = CGRect(x: 100, y: 100, width: 800, height: 600)
        _ = controller.update(
            at: 1,
            safeRegion: region,
            enabled: true,
            positionLocked: false,
            speed: 24,
            externalDragPosition: nil,
            dropRadius: 62,
            isHovering: false
        )
        let approaching = controller.update(
            at: 1.1,
            safeRegion: region,
            enabled: true,
            positionLocked: false,
            speed: 24,
            externalDragPosition: CGPoint(x: 410, y: 300),
            dropRadius: 62,
            isHovering: true
        )
        XCTAssertEqual(approaching.state, .fileHovering)
        XCTAssertLessThan(approaching.interactionMultiplier, 0.12)

        controller.beginAbsorption()
        let anchor = controller.logicalCenter
        let absorbing = controller.update(
            at: 2,
            safeRegion: region,
            enabled: true,
            positionLocked: false,
            speed: 24,
            externalDragPosition: nil,
            dropRadius: 62,
            isHovering: false
        )
        XCTAssertEqual(absorbing.state, .absorbing)
        XCTAssertEqual(absorbing.logicalCenter, anchor)
        XCTAssertEqual(absorbing.absorptionAnchor, anchor)
    }

    func testFrameHitchIsClampedAndDoesNotTeleport() {
        let controller = BlackHoleMotionController(
            center: CGPoint(x: 400, y: 300),
            seed: 19
        )
        let region = CGRect(x: 100, y: 100, width: 800, height: 600)
        _ = controller.update(
            at: 1,
            safeRegion: region,
            enabled: true,
            positionLocked: false,
            speed: 30,
            externalDragPosition: nil,
            dropRadius: 62,
            isHovering: false
        )
        let before = controller.logicalCenter
        let after = controller.update(
            at: 100,
            safeRegion: region,
            enabled: true,
            positionLocked: false,
            speed: 30,
            externalDragPosition: nil,
            dropRadius: 62,
            isHovering: false
        ).logicalCenter

        XCTAssertLessThan(hypot(after.x - before.x, after.y - before.y), 2)
    }
}
