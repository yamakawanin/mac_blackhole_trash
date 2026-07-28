import MetalKit
import XCTest
@testable import BlackHoleTrash

final class RenderingSanityTests: XCTestCase {
    func testNearAlignedCursorUsesStableThinLensImageBranches() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/BlackHolePort.metal"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains("bhSampleThinLensCursor"))
        XCTAssertTrue(source.contains("float theta[2]"))
        XCTAssertTrue(source.contains("Opposite parity"))
    }

    func testPostLensingParticlesCannotAppearInsideEventHorizon() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let particles = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/Particles.metal"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(particles.contains("float horizonVisibility = smoothstep("))
        XCTAssertTrue(particles.contains("out.pointSize *= horizonVisibility"))
    }

    func testDiskThreeDimensionalMotionRemainsSubtle() {
        let defaults = RenderSettings()
        XCTAssertLessThanOrEqual(defaults.diskTiltDegrees, 6)
        XCTAssertLessThanOrEqual(defaults.precessionSpeed, 0.5)
        XCTAssertLessThanOrEqual(defaults.nutationDegrees, 1.25)

        var extreme = defaults
        extreme.diskTiltDegrees = 18
        extreme.precessionSpeed = 2
        extreme.nutationDegrees = 4
        let shader = ShaderRenderSettings(extreme)
        XCTAssertLessThanOrEqual(shader.diskTiltRadians, 6 * .pi / 180)
        XCTAssertLessThanOrEqual(shader.precessionSpeed, 0.5)
        XCTAssertLessThanOrEqual(shader.nutationRadians, 1.25 * .pi / 180)
    }

    func testLensCoordinatesStayFiniteAtMinimumRadiusAndCenter() {
        let center = SIMD2<Float>(0.5, 0.5)
        let samples: [SIMD2<Float>] = [
            center,
            SIMD2(0.50001, 0.50001),
            SIMD2(0, 0),
            SIMD2(1, 1)
        ]

        for sample in samples {
            let value = UnifiedLensingModel.weakLensCoordinate(
                position: sample,
                center: center,
                massScale: 0,
                support: 0
            )
            XCTAssertTrue(value.x.isFinite)
            XCTAssertTrue(value.y.isFinite)
            XCTAssertTrue((0...1).contains(value.x))
            XCTAssertTrue((0...1).contains(value.y))
        }
    }

    @MainActor
    func testTemporalHistoryResetGenerationAdvances() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("Metal is unavailable")
        }
        let view = MTKView(frame: CGRect(x: 0, y: 0, width: 64, height: 64),
                           device: device)
        guard let renderer = MetalRenderer(view: view) else {
            return XCTFail("The compiled Metal library must create every pipeline")
        }

        let initial = renderer.temporalHistoryGeneration
        renderer.resetTemporalHistory()

        XCTAssertEqual(renderer.temporalHistoryGeneration, initial + 1)
    }

    func testAuthoritativePassOrderAndTransparentScissorRemainPresent() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let renderer = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Renderer/MetalRenderer.swift"
            ),
            encoding: .utf8
        )
        let orderedSymbols = [
            "encodeScene(",
            "encodeBlackHole(",
            "encodeParticles(",
            "encodeBloom(",
            "encodeTemporalAA(",
            "encodeComposite("
        ]
        var cursor = renderer.startIndex
        for symbol in orderedSymbols {
            guard let range = renderer.range(of: symbol, range: cursor..<renderer.endIndex)
            else { return XCTFail("Missing render pass \(symbol)") }
            cursor = range.upperBound
        }
        XCTAssertTrue(renderer.contains("setScissorRect"))

        let composite = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/PostProcessing.metal"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(composite.contains("premultiplied transparency"))
        XCTAssertTrue(composite.contains("straight * outputAlpha"))
        XCTAssertTrue(composite.contains("max(straight - 1.0, 0.0)"))
        XCTAssertFalse(composite.contains("if (edgePixels < 6.0)"))
        XCTAssertTrue(composite.contains("postQuinticCoverage"))
        XCTAssertTrue(composite.contains(
            "postQuinticCoverage(edgePixels / max(edgeFadePixels, 1.0))"
        ))
        XCTAssertTrue(composite.contains(
            "alpha * transparentCoverage * radialCoverage"
        ))
        XCTAssertTrue(composite.contains(
            "bloomEnergy = max(source.rgb - float3(1.0), 0.0)"
        ))
        XCTAssertTrue(composite.contains(
            "float bloomAlpha = saturate(excessBrightness * weight)"
        ))
        XCTAssertFalse(composite.contains("source.rgb * weight"))

        let lens = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/BlackHolePort.metal"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(lens.contains(
            "alpha * supportCoverage * distortionCoverage"
        ))
        XCTAssertTrue(lens.contains("smoothstep(0.5, 1.5, deflectionPixels)"))
        XCTAssertTrue(lens.contains("smoothstep(0.5, 1.5, displacementPixels)"))
        XCTAssertTrue(lens.contains("float alpha = saturate(max(backgroundAlpha,"))
        XCTAssertTrue(lens.contains("clamp(diskSupportScale, 4.25, 6.0)"))
        XCTAssertTrue(lens.contains(
            "supportCoverage = smoothstep(0.0, 1.5, supportEdgePixels)"
        ))

        let captureBridge = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Capture/CaptureTextureBridge.swift"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(captureBridge.contains(".bgra8Unorm_srgb"))

        let metalRendererSource = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Renderer/MetalRenderer.swift"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(metalRendererSource.contains(
            "metalLayer.colorspace = destinationColorSpace"
        ))
        XCTAssertTrue(metalRendererSource.contains(
            "view.colorPixelFormat = .bgra8Unorm_srgb"
        ))

        let screenCaptureSource = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Capture/ScreenCaptureManager.swift"
            ),
            encoding: .utf8
        )
        XCTAssertFalse(screenCaptureSource.contains(
            "configuration.colorSpaceName ="
        ))
    }

    func testProxiesAreAssembledBeforeAuthoritativeLensingPass() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scene = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/SceneAssembly.metal"
            ),
            encoding: .utf8
        )
        let lens = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/BlackHolePort.metal"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(scene.contains("proxyIconTexture"))
        XCTAssertFalse(scene.contains("cursorTexture"))
        XCTAssertTrue(lens.contains("unifiedSceneTexture.sample"))
        XCTAssertTrue(lens.contains("bhSampleOpticalCursor"))
        XCTAssertTrue(lens.contains("cursorTexture"))
        XCTAssertTrue(lens.contains("bhSampleOpticalDragProxy"))
        XCTAssertTrue(lens.contains("BHGeodesicReturningForegroundHit"))
        XCTAssertFalse(lens.contains("proxyIconTexture"))
        XCTAssertFalse(scene.contains("Finder retains the authoritative drag image"))
    }

    func testReferenceGeodesicUsesCanonicalRK4AndExactZeroMassIdentity() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let lens = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/BlackHolePort.metal"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(lens.contains("-state.x + 3.0 * state.x * state.x"))
        XCTAssertTrue(lens.contains("bhRK4Step"))
        XCTAssertTrue(lens.contains("k1 + 2.0 * k2 + 2.0 * k3 + k4"))
        XCTAssertTrue(lens.contains("BHPassedPeriapsis"))
        XCTAssertTrue(lens.contains("BHGeodesicReturningForegroundHit"))
        XCTAssertTrue(lens.contains("physicalMass <= 1e-6"))
        XCTAssertTrue(lens.contains(
            "return unifiedSceneTexture.sample(sceneSampler, in.uv)"
        ))
        XCTAssertFalse(lens.contains("bhAcceleration("))
    }

    func testPostProcessingPreservesZeroMassIdentityAndSharedRadius() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let post = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/PostProcessing.metal"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(post.contains(
            "if (frame.normalizedTrashMass <= 1e-6) return half4(current)"
        ))
        XCTAssertTrue(post.contains("blackHoleVisualMassScale("))
        XCTAssertFalse(post.contains("max(settings.holeRadius, 0.025)"))
    }

    func testQualityPresetsMeetReferenceRK4StepBudgets() {
        XCTAssertEqual(QualityPreset.low.geodesicSteps, 64)
        XCTAssertEqual(QualityPreset.medium.geodesicSteps, 128)
        XCTAssertEqual(QualityPreset.high.geodesicSteps, 256)
        XCTAssertEqual(QualityPreset.ultra.geodesicSteps, 384)
        XCTAssertEqual(QualityPreset.originalGhosttyMatch.geodesicSteps, 512)
        XCTAssertEqual(QualityPreset.low.preferredFramesPerSecond, 30)
        XCTAssertEqual(QualityPreset.medium.preferredFramesPerSecond, 45)
        XCTAssertEqual(QualityPreset.high.preferredFramesPerSecond, 60)
        XCTAssertEqual(QualityPreset.ultra.preferredFramesPerSecond, 120)
    }

    func testFileMatterUsesMeshThenUnifiedGPUHierarchy() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let absorption = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Shaders/FileAbsorption.metal"
            ),
            encoding: .utf8
        )
        let renderer = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/Renderer/MetalRenderer.swift"
            ),
            encoding: .utf8
        )

        XCTAssertTrue(absorption.contains("const uint cellsPerAxis = 15u"))
        XCTAssertTrue(absorption.contains("fileMeshVertex"))
        XCTAssertTrue(absorption.contains("fileAbsorptionUpdateKernel"))
        XCTAssertTrue(absorption.contains("largeCount + id"))
        XCTAssertTrue(absorption.contains("fileTrailVertex"))
        XCTAssertTrue(absorption.contains("particle.sourceUV"))
        XCTAssertFalse(absorption.contains("absorptionOrbit"))
        XCTAssertTrue(renderer.contains("fileMeshPipeline"))
        XCTAssertTrue(renderer.contains("fileTrailPipeline"))
    }

    func testRequiredRendererControlsArePersistentSettings() {
        let settings = RenderSettings()
        XCTAssertTrue(settings.lensingEnabled)
        XCTAssertFalse(settings.referenceRK4Mode)
        XCTAssertTrue(settings.cursorDelayEnabled)
        XCTAssertEqual(settings.cursorDelayStrength, 1)
        XCTAssertEqual(settings.absorptionQualityPreset, .high)
    }
}
