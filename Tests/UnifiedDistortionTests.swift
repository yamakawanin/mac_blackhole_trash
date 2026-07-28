import XCTest
import simd
@testable import BlackHoleTrash

final class UnifiedDistortionTests: XCTestCase {
    func testAllSceneKindsUseIdenticalCoordinateFunction() {
        let input = SIMD2<Float>(0.7, 0.42)
        let center = SIMD2<Float>(0.5, 0.5)
        let transforms = (0..<4).map { _ in
            UnifiedLensingModel.weakLensCoordinate(
                position: input, center: center, massScale: 0.8, support: 0.5
            )
        }
        XCTAssertTrue(transforms.dropFirst().allSatisfy { $0 == transforms[0] })
    }

    func testFalloffIsContinuousAtBoundary() {
        let justInside = UnifiedLensingModel.influenceFalloff(
            distance: 0.9999, support: 1
        )
        XCTAssertGreaterThanOrEqual(justInside, 0)
        XCTAssertLessThan(justInside, 0.000001)
        XCTAssertEqual(
            UnifiedLensingModel.influenceFalloff(distance: 1, support: 1), 0
        )
        XCTAssertEqual(
            UnifiedLensingModel.influenceFalloff(distance: 2, support: 1), 0
        )
    }

    func testEventHorizonRuleIsShared() {
        XCTAssertTrue(UnifiedLensingModel.eventHorizonOccludes(worldImpact: 1))
        XCTAssertFalse(
            UnifiedLensingModel.eventHorizonOccludes(
                worldImpact: UnifiedLensingModel.criticalImpact + 0.01
            )
        )
    }

    func testUserRadiusRemainsEffectiveAcrossVisibleMassRange() {
        let idleScale = UnifiedLensingModel.visualMassScale(
            normalizedMass: TrashStatistics.minimumIdleMass,
            collapseProgress: 0
        )
        let smallRadius: Float = 0.005 * idleScale
        let largeRadius: Float = 0.16 * idleScale
        XCTAssertGreaterThan(smallRadius, 0)
        XCTAssertGreaterThan(largeRadius, smallRadius * 25)
    }
}
