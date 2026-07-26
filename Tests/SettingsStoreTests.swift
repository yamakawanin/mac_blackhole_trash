import XCTest
@testable import BlackHoleTrash

final class SettingsStoreTests: XCTestCase {
    func testRenderSettingsRoundTrip() {
        let key = "renderSettingsV3"
        let previous = UserDefaults.standard.data(forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        var settings = RenderSettings()
        settings.apply(.quasar)
        settings.qualityPreset = .ultra
        settings.diagnosticsEnabled = true
        let store = SettingsStore()
        store.save(settings)
        XCTAssertEqual(store.loadRenderSettings(), settings)
    }

    func testLegacySettingsMergeKeepsExistingValuesAndAddsNewDefaults() throws {
        let key = "renderSettingsV3"
        let previous = UserDefaults.standard.data(forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        let encoded = try JSONEncoder().encode(RenderSettings())
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        object["holeRadius"] = 0.07
        object["cursorAfterimageIntensity"] = 0.2
        object.removeValue(forKey: "absorptionAnimationEnabled")
        object.removeValue(forKey: "tidalDeformationStrength")
        object.removeValue(forKey: "debugMode")
        UserDefaults.standard.set(
            try JSONSerialization.data(withJSONObject: object),
            forKey: key
        )

        let loaded = SettingsStore().loadRenderSettings()
        XCTAssertEqual(loaded.holeRadius, 0.07, accuracy: 0.0001)
        XCTAssertEqual(loaded.cursorAfterimageIntensity, 0.55, accuracy: 0.0001)
        XCTAssertTrue(loaded.absorptionAnimationEnabled)
        XCTAssertEqual(loaded.tidalDeformationStrength, 1)
        XCTAssertEqual(loaded.debugMode, .none)
    }
}
