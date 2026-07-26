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

    func testInactiveLiveDesktopDoesNotSubstituteProceduralStars() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scene = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/SceneAssembly.metal"
            ),
            encoding: .utf8
        )
        let renderer = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Renderer/MetalRenderer.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(scene.contains("if (capture.proceduralActive != 0)"))
        XCTAssertTrue(renderer.contains(
            "proceduralActive: proceduralBackgroundEnabled ? 1 : 0"
        ))
    }
}
