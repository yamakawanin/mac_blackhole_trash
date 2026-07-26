import Foundation

struct SettingsStore {
    private let key = "renderSettingsV3"

    func loadRenderSettings() -> RenderSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(RenderSettings.self, from: data)
        else { return RenderSettings() }
        return value
    }

    func save(_ value: RenderSettings) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

