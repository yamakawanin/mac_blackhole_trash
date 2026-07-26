import AppKit
import Combine
import UniformTypeIdentifiers

enum AppLanguage: String, CaseIterable, Identifiable {
    case english
    case simplifiedChinese

    var id: String { rawValue }

    var nativeTitle: String {
        switch self {
        case .english: "English"
        case .simplifiedChinese: "简体中文"
        }
    }
}

enum DisplayMode: String, CaseIterable, Identifiable {
    case desktopOnly
    case alwaysOnTop
    case duringDrag

    var id: String { rawValue }
    func title(language: AppLanguage) -> String {
        switch (self, language) {
        case (.desktopOnly, .english): "Desktop Only"
        case (.desktopOnly, .simplifiedChinese): "仅桌面"
        case (.alwaysOnTop, .english): "Always on Top"
        case (.alwaysOnTop, .simplifiedChinese): "始终置顶"
        case (.duringDrag, .english): "Show During Drag Only"
        case (.duringDrag, .simplifiedChinese): "仅拖拽时显示"
        }
    }
}

enum BackgroundMode: String, CaseIterable, Identifiable {
    case proceduralStars
    case selectedImage
    case liveDesktop

    var id: String { rawValue }
    func title(language: AppLanguage) -> String {
        switch (self, language) {
        case (.proceduralStars, .english): "Procedural Stars"
        case (.proceduralStars, .simplifiedChinese): "程序化星空"
        case (.selectedImage, .english): "Selected Image"
        case (.selectedImage, .simplifiedChinese): "选择的图片"
        case (.liveDesktop, .english): "Live Desktop"
        case (.liveDesktop, .simplifiedChinese): "实时桌面"
        }
    }
}

enum DebugSimulation: String, CaseIterable, Identifiable {
    case oneDraggedFile
    case severalDraggedFiles
    case cancelledDrag
    case successfulDrop
    case failedTrashOperation
    case emptyTrashCollapse
    case hawkingBurst
    case permissionDenial

    var id: String { rawValue }
    var title: String {
        switch self {
        case .oneDraggedFile: "One Dragged File"
        case .severalDraggedFiles: "Several Dragged Files"
        case .cancelledDrag: "Cancelled Drag"
        case .successfulDrop: "Successful Drop"
        case .failedTrashOperation: "Failed Trash Operation"
        case .emptyTrashCollapse: "Empty Trash Collapse"
        case .hawkingBurst: "Hawking-Radiation Burst"
        case .permissionDenial: "Screen Permission Denial"
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var statistics = TrashStatistics.empty
    @Published var lastError: String?
    @Published var dragState: DragState = .idle
    @Published var rendererSettings: RenderSettings
    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "appLanguage") }
    }
    @Published var displayMode: DisplayMode {
        didSet { UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode") }
    }
    @Published var demoMass: DemoMass = .real
    @Published var isOverlayVisible = true
    @Published var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    @Published var positionLocked: Bool {
        didSet { UserDefaults.standard.set(positionLocked, forKey: "positionLocked") }
    }
    @Published var desktopCaptureEnabled: Bool {
        didSet {
            UserDefaults.standard.set(
                desktopCaptureEnabled,
                forKey: "desktopCaptureEnabled"
            )
        }
    }
    @Published var desktopCaptureState: DesktopCaptureState = .disabled
    @Published var backgroundMode: BackgroundMode {
        didSet { UserDefaults.standard.set(backgroundMode.rawValue, forKey: "backgroundMode") }
    }
    @Published var selectedImageURL: URL?

    let trashManager = TrashManager()
    let settingsStore = SettingsStore()
    weak var windowController: BlackHoleWindowController?
    private var refreshTask: Task<Void, Never>?

    init() {
        rendererSettings = settingsStore.loadRenderSettings()
        language = AppLanguage(
            rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? ""
        ) ?? .english
        displayMode = DisplayMode(
            rawValue: UserDefaults.standard.string(forKey: "displayMode") ?? ""
        ) ?? .desktopOnly
        positionLocked = UserDefaults.standard.object(forKey: "positionLocked") as? Bool ?? true
        desktopCaptureEnabled =
            UserDefaults.standard.object(forKey: "desktopCaptureEnabled") as? Bool ?? false
        backgroundMode = BackgroundMode(
            rawValue: UserDefaults.standard.string(forKey: "backgroundMode") ?? ""
        ) ?? .proceduralStars
        selectedImageURL = UserDefaults.standard.string(
            forKey: "selectedImagePath"
        ).map(URL.init(fileURLWithPath:))
    }

    var normalizedMass: Float {
        if let bytes = demoMass.bytes {
            return TrashStatistics.normalizedMass(totalBytes: bytes)
        }
        return TrashStatistics.normalizedMass(totalBytes: statistics.totalBytes)
    }

    /// Filesystem state remains authoritative; this only controls whether a
    /// successful Trash result starts the visual matter simulation.
    var absorptionAnimationEnabled: Bool {
        rendererSettings.absorptionAnimationEnabled
    }

    func text(_ english: String, _ chinese: String) -> String {
        language == .simplifiedChinese ? chinese : english
    }

    func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(
            Selector(("showSettingsWindow:")),
            to: nil,
            from: nil
        )
    }

    func refreshTrash() {
        refreshTask?.cancel()
        refreshTask = Task {
            let result = await trashManager.statistics()
            guard !Task.isCancelled else { return }
            statistics = result
            windowController?.updateRenderState()
        }
    }

    func persistSettings() {
        settingsStore.save(rendererSettings)
        windowController?.updateRenderState()
    }

    func setDisplayMode(_ mode: DisplayMode) {
        displayMode = mode
        windowController?.applyDisplayMode()
    }

    func setPositionLocked(_ locked: Bool) {
        positionLocked = locked
        windowController?.applyPositionLock()
    }

    func setDesktopCaptureEnabled(_ enabled: Bool) {
        if !enabled {
            desktopCaptureEnabled = false
            desktopCaptureState = .disabled
            Task { await windowController?.setDesktopCaptureEnabled(false) }
            return
        }

        let alert = NSAlert()
        alert.messageText = text(
            "Enable Live Desktop Lensing?",
            "启用实时桌面引力透镜？"
        )
        alert.informativeText =
            text(
                "BlackHole Trash will capture only your display for local, in-memory " +
                "Metal lensing. The system cursor is excluded. Frames are never saved " +
                "or uploaded, and the app’s own windows are excluded to prevent recursion.",
                "BlackHole Trash 只会在本机内存中捕获当前显示器，用于 Metal 引力透镜。" +
                "系统鼠标不会被捕获，画面不会保存或上传，并会排除应用自身窗口以避免递归。"
            )
        alert.addButton(withTitle: text("Continue", "继续"))
        alert.addButton(withTitle: text("Cancel", "取消"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else {
            desktopCaptureEnabled = false
            return
        }

        desktopCaptureState = .requestingPermission
        let permitted = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
        guard permitted else {
            desktopCaptureEnabled = false
            desktopCaptureState = .denied
            return
        }
        desktopCaptureEnabled = true
        Task { await windowController?.setDesktopCaptureEnabled(true) }
    }

    func setBackgroundMode(_ mode: BackgroundMode) {
        backgroundMode = mode
        windowController?.applyBackgroundMode()
        switch mode {
        case .proceduralStars:
            setDesktopCaptureEnabled(false)
            windowController?.setSelectedImage(nil)
        case .selectedImage:
            setDesktopCaptureEnabled(false)
            if selectedImageURL == nil { chooseBackgroundImage() }
            windowController?.setSelectedImage(selectedImageURL)
        case .liveDesktop:
            windowController?.setSelectedImage(nil)
            setDesktopCaptureEnabled(true)
        }
    }

    func chooseBackgroundImage() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        panel.message = text(
            "Choose an image to lens behind the black hole",
            "选择一张用于黑洞引力透镜的背景图片"
        )
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        selectedImageURL = url
        backgroundMode = .selectedImage
        UserDefaults.standard.set(url.path, forKey: "selectedImagePath")
        setDesktopCaptureEnabled(false)
        windowController?.setSelectedImage(url)
    }

    func emptyTrash() {
        guard statistics.itemCount > 0 else { return }
        let alert = NSAlert()
        alert.messageText = text("Empty Trash?", "清空废纸篓？")
        alert.informativeText =
            text(
                "\(statistics.itemCount) item(s), approximately \(statistics.formattedSize). " +
                "Permanent deletion normally cannot be undone.",
                "\(statistics.itemCount) 个项目，约 \(statistics.formattedSize)。" +
                "永久删除通常无法撤销。"
            )
        alert.alertStyle = .critical
        alert.addButton(withTitle: text("Empty Trash", "清空废纸篓"))
        alert.addButton(withTitle: text("Cancel", "取消"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        windowController?.beginCollapse()
        Task {
            do {
                try await trashManager.emptyTrash()
                windowController?.completeCollapse(success: true)
            } catch {
                lastError = error.localizedDescription
                windowController?.completeCollapse(success: false)
            }
            refreshTrash()
        }
    }

    #if DEBUG
    func runDebugSimulation(_ simulation: DebugSimulation) {
        lastError = nil
        switch simulation {
        case .oneDraggedFile:
            dragState = .hovering
            windowController?.simulateExternalDrag(cancelAfter: nil)
        case .severalDraggedFiles:
            dragState = .consuming
            windowController?.simulateSuccessfulDrop(itemCount: 7)
        case .cancelledDrag:
            dragState = .hovering
            windowController?.simulateExternalDrag(cancelAfter: 0.65)
        case .successfulDrop:
            dragState = .consuming
            windowController?.simulateSuccessfulDrop(itemCount: 1)
        case .failedTrashOperation:
            dragState = .failed
            lastError = "Debug simulation: the Trash operation was rejected."
            windowController?.simulateFailedDrop(itemCount: 2)
        case .emptyTrashCollapse:
            windowController?.beginCollapse()
            windowController?.completeCollapse(success: true)
        case .hawkingBurst:
            windowController?.beginCollapse()
            windowController?.completeCollapse(success: true)
        case .permissionDenial:
            desktopCaptureEnabled = false
            desktopCaptureState = .denied
            Task { await windowController?.setDesktopCaptureEnabled(false) }
        }
    }
    #endif
}

enum DemoMass: String, CaseIterable, Identifiable {
    case real, empty, mb10, gb1, gb10, gb100
    var id: String { rawValue }
    var title: String {
        switch self {
        case .real: "Real Trash"
        case .empty: "Empty"
        case .mb10: "10 MB"
        case .gb1: "1 GB"
        case .gb10: "10 GB"
        case .gb100: "100 GB"
        }
    }
    var bytes: Int64? {
        switch self {
        case .real: nil
        case .empty: 0
        case .mb10: 10_000_000
        case .gb1: 1_000_000_000
        case .gb10: 10_000_000_000
        case .gb100: 100_000_000_000
        }
    }
}
