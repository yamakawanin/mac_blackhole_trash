import XCTest
@testable import BlackHoleTrash

final class DropValidatorTests: XCTestCase {
    func testMissingFileIsRejectedWithoutMutation() {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString)
        let result = DropValidator().validate([url])
        if case .success = result {
            XCTFail("Missing URL must be rejected")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testEmptyDropIsRejected() {
        if case .success = DropValidator().validate([]) {
            XCTFail("Empty drop must not be accepted")
        }
    }
}

