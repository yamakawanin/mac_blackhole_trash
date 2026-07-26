import XCTest
@testable import BlackHoleTrash

final class UniformLayoutTests: XCTestCase {
    func testSwiftMetalUniformABI() {
        XCTAssertEqual(MemoryLayout<FrameUniforms>.stride, 72)
        XCTAssertEqual(MemoryLayout<InteractionUniforms>.stride, 64)
        XCTAssertEqual(MemoryLayout<CaptureUniforms>.stride, 32)
        XCTAssertEqual(MemoryLayout<ShaderRenderSettings>.stride, 88)
    }
}
