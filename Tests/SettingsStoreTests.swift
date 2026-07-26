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
}

