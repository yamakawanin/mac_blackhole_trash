import Foundation

enum CapturePresentationPolicy {
    static func stateAfterPermissionRequest(
        requestGranted: Bool,
        permissionPreflightPassed: Bool
    ) -> DesktopCaptureState {
        if permissionPreflightPassed { return .requestingPermission }
        return requestGranted ? .restartRequired : .denied
    }

    static func stateAfterStartFailure(
        permissionPreflightPassed: Bool,
        message: String?
    ) -> DesktopCaptureState {
        guard permissionPreflightPassed else { return .restartRequired }
        if let message { return .failed(message) }
        return .denied
    }

    static func claimsRealDesktopDistortion(
        captureState: DesktopCaptureState,
        hasValidTexture: Bool
    ) -> Bool {
        captureState == .active && hasValidTexture
    }
}
