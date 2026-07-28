import XCTest

final class AppIconTests: XCTestCase {
    func testMacAppIconContainsEveryRequiredSize() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let iconSet = root.appendingPathComponent(
            "BlackHoleTrash/Assets.xcassets/AppIcon.appiconset"
        )
        let contents = try String(
            contentsOf: iconSet.appendingPathComponent("Contents.json"),
            encoding: .utf8
        )
        for filename in [
            "icon_16x16.png",
            "icon_16x16@2x.png",
            "icon_32x32.png",
            "icon_32x32@2x.png",
            "icon_128x128.png",
            "icon_128x128@2x.png",
            "icon_256x256.png",
            "icon_256x256@2x.png",
            "icon_512x512.png",
            "icon_512x512@2x.png"
        ] {
            XCTAssertTrue(contents.contains(filename))
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: iconSet.appendingPathComponent(filename).path
                )
            )
        }
    }
}
