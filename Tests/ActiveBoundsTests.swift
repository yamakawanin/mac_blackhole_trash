import XCTest
@testable import BlackHoleTrash

final class ActiveBoundsTests: XCTestCase {
    func testDefaultDoesNotUseFullDisplayGeodesicTarget() {
        let side = ActiveRenderBoundsModel.sideLength(
            holeRadius: 0.02,
            diskOuter: 8,
            maximumSide: 1080
        )
        XCTAssertLessThan(side, 1080)
        XCTAssertFalse(
            ActiveRenderBoundsModel.usesFullDisplay(
                activeSide: side,
                displaySize: CGSize(width: 1920, height: 1080)
            )
        )
    }

    func testBoundsExpandForLargeDiskAndRemainCapped() {
        let small = ActiveRenderBoundsModel.sideLength(
            holeRadius: 0.02,
            diskOuter: 8,
            maximumSide: 1080
        )
        let large = ActiveRenderBoundsModel.sideLength(
            holeRadius: 0.05,
            diskOuter: 16,
            maximumSide: 1080
        )
        XCTAssertGreaterThan(large, small)
        XCTAssertLessThanOrEqual(large, 1080)
    }
}
