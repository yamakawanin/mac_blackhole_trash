import XCTest
@testable import BlackHoleTrash

final class TrashStatisticsTests: XCTestCase {
    func testStatisticsDoNotFollowSymbolicLinkOutsideRoot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("BlackHoleTrashStats-\(UUID().uuidString)")
        let inside = root.appendingPathComponent("inside")
        let outside = FileManager.default.temporaryDirectory
            .appendingPathComponent("BlackHoleTrashOutside-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 32).write(
            to: inside.appendingPathComponent("small.bin")
        )
        try Data(repeating: 2, count: 4096).write(to: outside)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("outside-link"),
            withDestinationURL: outside
        )
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outside)
        }

        let statistics = TrashStatisticsScanner.scan(directory: root)
        XCTAssertEqual(statistics.itemCount, 2)
        XCTAssertLessThan(statistics.totalBytes, 4096)
        XCTAssertGreaterThanOrEqual(statistics.totalBytes, 32)
    }
}
