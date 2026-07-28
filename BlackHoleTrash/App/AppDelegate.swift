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
        if appState.backgroundMode == .liveDesktop,
           !appState.desktopCaptureEnabled {
            DispatchQueue.main.async { [weak appState] in
                appState?.recheckDesktopCapturePermission()
            }
        }
        #if DEBUG
        if ProcessInfo.processInfo.environment[
            "BLACKHOLE_DIAGNOSTIC_OPEN_SETTINGS"
        ] == "1" {
            DispatchQueue.main.async { [weak appState] in
                appState?.openSettings()
            }
        }
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        windows?.tearDown()
        trashMonitor?.stop()
    }
}
