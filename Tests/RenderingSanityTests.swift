import MetalKit
import XCTest
@testable import BlackHoleTrash

final class RenderingSanityTests: XCTestCase {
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
        XCTAssertTrue(composite.contains("straight * alpha"))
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
        XCTAssertFalse(lens.contains("proxyIconTexture"))
    }
}
