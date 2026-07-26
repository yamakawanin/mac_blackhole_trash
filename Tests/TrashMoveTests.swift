import Foundation
import XCTest
@testable import BlackHoleTrash

private struct StubTrashOperator: TrashFileOperating {
    enum Mode: Sendable { case succeed, fail }
    let mode: Mode

    func trashItem(at sourceURL: URL) throws -> URL? {
        switch mode {
        case .succeed:
            return URL(fileURLWithPath: "/mock-trash")
                .appendingPathComponent(sourceURL.lastPathComponent)
        case .fail:
            throw CocoaError(.fileWriteNoPermission)
        }
    }
}

final class TrashMoveTests: XCTestCase {
    func testSuccessfulMoveReturnsResultingTrashURL() async {
        let manager = TrashManager(
            fileOperator: StubTrashOperator(mode: .succeed)
        )
        let source = URL(fileURLWithPath: "/tmp/black-hole-success.txt")

        let results = await manager.moveToTrash([source])

        guard case .success(let destination)? = results[source] else {
            return XCTFail("Expected a successful per-item result")
        }
        XCTAssertEqual(destination?.lastPathComponent, source.lastPathComponent)
    }

    func testFailedMovePreservesPerItemError() async {
        let manager = TrashManager(
            fileOperator: StubTrashOperator(mode: .fail)
        )
        let source = URL(fileURLWithPath: "/tmp/black-hole-failure.txt")

        let results = await manager.moveToTrash([source])

        guard case .failure(let error)? = results[source] else {
            return XCTFail("Expected a failed per-item result")
        }
        XCTAssertEqual((error as? CocoaError)?.code, .fileWriteNoPermission)
    }
}
