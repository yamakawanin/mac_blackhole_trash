import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private var windows: BlackHoleWindowController?
    private var trashMonitor: TrashMonitor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        windows = BlackHoleWindowController(appState: appState)
        windows?.install()
        trashMonitor = TrashMonitor { [weak appState] in
            appState?.refreshTrash()
        }
        trashMonitor?.start()
        appState.refreshTrash()
    }

    func applicationWillTerminate(_ notification: Notification) {
        windows?.tearDown()
        trashMonitor?.stop()
    }
}
