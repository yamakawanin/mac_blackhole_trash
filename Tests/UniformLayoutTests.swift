import XCTest
@testable import BlackHoleTrash

final class UniformLayoutTests: XCTestCase {
    func testSwiftMetalUniformABI() {
        XCTAssertEqual(MemoryLayout<FrameUniforms>.stride, 72)
        XCTAssertEqual(MemoryLayout<InteractionUniforms>.stride, 64)
        XCTAssertEqual(MemoryLayout<CaptureUniforms>.stride, 32)
        XCTAssertEqual(MemoryLayout<CursorDelaySample>.stride, 16)
        XCTAssertEqual(MemoryLayout<CursorOpticsUniforms>.stride, 56)
        XCTAssertEqual(MemoryLayout<DragOpticsUniforms>.stride, 48)
        XCTAssertEqual(MemoryLayout<FileAbsorptionUniforms>.stride, 80)
        XCTAssertEqual(MemoryLayout<ShaderRenderSettings>.stride, 108)
    }
}
