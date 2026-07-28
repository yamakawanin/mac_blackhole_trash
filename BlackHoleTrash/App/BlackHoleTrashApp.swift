import SwiftUI

@main
struct BlackHoleTrashApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("BlackHole Trash", systemImage: "circle.circle.fill") {
            MenuBarView()
                .environmentObject(delegate.appState)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environmentObject(delegate.appState)
        }
        .defaultSize(width: 620, height: 620)
    }
}
