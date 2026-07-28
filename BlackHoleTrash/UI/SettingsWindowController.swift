import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let appState: AppState

    init(appState: AppState) {
        self.appState = appState
        let rootView = SettingsView().environmentObject(appState)
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = appState.text("BlackHole Trash Settings", "BlackHole Trash 设置")
        window.setContentSize(NSSize(width: 620, height: 620))
        window.minSize = NSSize(width: 620, height: 620)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        guard let window else { return }
        window.title = appState.text(
            "BlackHole Trash Settings",
            "BlackHole Trash 设置"
        )
        if !window.isVisible {
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        if let path = ProcessInfo.processInfo.environment[
            "BLACKHOLE_DIAGNOSTIC_SETTINGS_STATE"
        ] {
            let state = "visible=\(window.isVisible);title=\(window.title)"
            try? state.write(
                toFile: path,
                atomically: true,
                encoding: .utf8
            )
        }
    }
}
