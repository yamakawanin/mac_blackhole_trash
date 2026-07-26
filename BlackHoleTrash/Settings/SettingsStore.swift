import Foundation

struct SettingsStore {
    private let key = "renderSettingsV3"

    func loadRenderSettings() -> RenderSettings {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return RenderSettings()
        }
        var value: RenderSettings
        if let decoded = try? JSONDecoder().decode(
            RenderSettings.self,
            from: data
        ) {
            value = decoded
        } else {
            // New settings fields should not erase a user's existing visual
            // tuning. Merge legacy JSON keys over encoded current defaults.
            guard let defaultData = try? JSONEncoder().encode(RenderSettings()),
                  var defaults = try? JSONSerialization.jsonObject(
                    with: defaultData
                  ) as? [String: Any],
                  let legacy = try? JSONSerialization.jsonObject(
                    with: data
                  ) as? [String: Any]
            else { return RenderSettings() }
            defaults.merge(legacy) { _, saved in saved }
            guard let mergedData = try? JSONSerialization.data(
                      withJSONObject: defaults
                  ),
                  let merged = try? JSONDecoder().decode(
                      RenderSettings.self,
                      from: mergedData
                  )
            else { return RenderSettings() }
            value = merged
        }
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
