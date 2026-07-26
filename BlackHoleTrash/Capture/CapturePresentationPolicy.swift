import Foundation

enum CapturePresentationPolicy {
    static func claimsRealDesktopDistortion(
        captureState: DesktopCaptureState,
        hasValidTexture: Bool
    ) -> Bool {
        captureState == .active && hasValidTexture
    }
}

