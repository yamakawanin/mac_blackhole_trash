import XCTest
@testable import BlackHoleTrash

final class CaptureFallbackTests: XCTestCase {
    func testDeniedCaptureNeverClaimsDesktopDistortion() {
        XCTAssertFalse(
            CapturePresentationPolicy.claimsRealDesktopDistortion(
                captureState: .denied,
                hasValidTexture: false
            )
        )
        XCTAssertFalse(
            CapturePresentationPolicy.claimsRealDesktopDistortion(
                captureState: .active,
                hasValidTexture: false
            )
        )
        XCTAssertTrue(
            CapturePresentationPolicy.claimsRealDesktopDistortion(
                captureState: .active,
                hasValidTexture: true
            )
        )
    }

    func testBackgroundModesExcludeProceduralFallbackAndDefaultToLiveDesktop() {
        XCTAssertEqual(BackgroundMode.allCases, [.liveDesktop, .selectedImage])
        XCTAssertEqual(
            BackgroundMode(rawValue: "proceduralStars") ?? .liveDesktop,
            .liveDesktop
        )
    }

    func testStalePermissionPreflightRequestsRestartInsteadOfClaimingDenial() {
        XCTAssertEqual(
            CapturePresentationPolicy.stateAfterPermissionRequest(
                requestGranted: true,
                permissionPreflightPassed: false
            ),
            .restartRequired
        )
        XCTAssertEqual(
            CapturePresentationPolicy.stateAfterPermissionRequest(
                requestGranted: false,
                permissionPreflightPassed: false
            ),
            .denied
        )
        XCTAssertEqual(
            CapturePresentationPolicy.stateAfterPermissionRequest(
                requestGranted: true,
                permissionPreflightPassed: true
            ),
            .requestingPermission
        )
        XCTAssertEqual(
            CapturePresentationPolicy.stateAfterStartFailure(
                permissionPreflightPassed: false,
                message: "Screen capture permission denied"
            ),
            .restartRequired
        )
        XCTAssertEqual(
            CapturePresentationPolicy.stateAfterStartFailure(
                permissionPreflightPassed: true,
                message: "Display disappeared"
            ),
            .failed("Display disappeared")
        )
    }
}
