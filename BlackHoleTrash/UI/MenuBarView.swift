import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "circle.circle.fill")
                    .font(.title)
                VStack(alignment: .leading) {
                    Text("BlackHole Trash").font(.headline)
                    Text(appState.text(
                        "\(appState.statistics.itemCount) item(s) · \(appState.statistics.formattedSize)",
                        "\(appState.statistics.itemCount) 个项目 · \(appState.statistics.formattedSize)"
                    ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Menu(appState.text("Display Mode", "显示模式")) {
                ForEach(DisplayMode.allCases) { mode in
                    Button {
                        appState.setDisplayMode(mode)
                    } label: {
                        if appState.displayMode == mode {
                            Label(
                                mode.title(language: appState.language),
                                systemImage: "checkmark"
                            )
                        } else {
                            Text(mode.title(language: appState.language))
                        }
                    }
                    .keyboardShortcut(
                        KeyEquivalent(Character(String(DisplayMode.allCases.firstIndex(of: mode)! + 1))),
                        modifiers: .option
                    )
                }
            }

            #if DEBUG
            Picker(appState.text("Demo mass", "模拟质量"), selection: $appState.demoMass) {
                ForEach(DemoMass.allCases) { value in
                    Text(value.title).tag(value)
                }
            }
            .onChange(of: appState.demoMass) { _, _ in appState.windowController?.updateRenderState() }
            #endif

            Divider()
            Button(appState.text("Refresh Trash", "刷新废纸篓")) {
                appState.refreshTrash()
            }
            Button(
                appState.text("Empty Trash…", "清空废纸篓…"),
                role: .destructive
            ) {
                appState.emptyTrash()
            }
                .disabled(appState.statistics.itemCount == 0)
            SettingsLink { Text(appState.text("Settings…", "设置…")) }
            Divider()
            Button(appState.text(
                "Quit BlackHole Trash",
                "退出 BlackHole Trash"
            )) {
                NSApp.terminate(nil)
            }
        }
        .padding(14)
        .frame(width: 290)
        .alert(
            appState.text("Operation failed", "操作失败"),
            isPresented: Binding(
                get: { appState.lastError != nil },
                set: { if !$0 { appState.lastError = nil } }
            )
        ) {
            Button(appState.text("OK", "确定")) { appState.lastError = nil }
        } message: {
            Text(appState.lastError ?? "")
        }
    }
}
