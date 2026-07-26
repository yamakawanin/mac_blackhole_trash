import Foundation

struct SettingsStore {
    private let key = "renderSettingsV3"

    func loadRenderSettings() -> RenderSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              var value = try? JSONDecoder().decode(RenderSettings.self, from: data)
        else { return RenderSettings() }
        // V3 stored the old scene-baked echo in a 0...0.35 range. Preserve
        // the user's relative choice while migrating to the independent
        // optical-image source, which needs a conventional alpha range.
        if value.cursorAfterimageIntensity <= 0.35 {
            value.cursorAfterimageIntensity = min(
                value.cursorAfterimageIntensity * 2.75,
                1
            )
        }
        return value
    }

    func save(_ value: RenderSettings) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
