import AppKit

@MainActor
final class DragDropView: NSView {
    weak var appState: AppState?
    var pointerTracker: PointerInteractionTracker?
    var onInteractionChanged: (() -> Void)?
    var onMove: ((CGPoint, Bool) -> Void)?
    var isPositionLocked = true {
        didSet {
            // Unlocking changes interaction only. Keep the transparent target
            // visually invisible so it never adds a UI ring around the lens.
            layer?.borderWidth = 0
            layer?.backgroundColor = NSColor.clear.cgColor
            layer?.shadowOpacity = 0
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }
    private let validator = DropValidator()
    private let dragVelocityTracker = DragVelocityTracker()
    private var trackingAreaReference: NSTrackingArea?
    private var movementStarted = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        // The target lives in a nonactivating panel, so it must accept the
        // first click even while another application is active. Otherwise
        // every click can be discarded as an activation click.
        true
    }

    override func updateTrackingAreas() {
        if let trackingAreaReference { removeTrackingArea(trackingAreaReference) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingAreaReference = area
        super.updateTrackingAreas()
    }

    override func resetCursorRects() {
        if !isPositionLocked { addCursorRect(bounds, cursor: .openHand) }
        super.resetCursorRects()
    }

    override func mouseMoved(with event: NSEvent) {
        updatePointer(location: convert(event.locationInWindow, from: nil), external: false)
    }

    override func mouseEntered(with event: NSEvent) {
        updatePointer(
            location: convert(event.locationInWindow, from: nil),
            external: false
        )
    }

    override func mouseDown(with event: NSEvent) {
        guard !isPositionLocked else { return }
        movementStarted = true
        onMove?(NSEvent.mouseLocation, false)
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isPositionLocked, movementStarted else { return }
        onMove?(NSEvent.mouseLocation, false)
    }

    override func mouseUp(with event: NSEvent) {
        guard !isPositionLocked, movementStarted else { return }
        movementStarted = false
        onMove?(NSEvent.mouseLocation, true)
    }

    override func mouseExited(with event: NSEvent) {
        pointerTracker?.cancel()
        onInteractionChanged?()
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let contextMenu = menu(for: event) else { return }
        NSMenu.popUpContextMenu(contextMenu, with: event, for: self)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        appState?.dragState = .detected
        let previews = candidateURLs(sender).compactMap(DragVisualProxy.init)
        appState?.windowController?.beginForegroundDragPreview(
            proxies: previews
        )
        updateDrag(sender)
        appState?.windowController?.setDragOverlayVisible(true)
        return previews.isEmpty ? [] : .move
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        updateDrag(sender)
        let point = convert(sender.draggingLocation, from: nil)
        let distance = hypot(point.x - bounds.midX, point.y - bounds.midY)
        appState?.dragState =
            distance < DropTargetGeometry.dropRadius ? .insideDropZone :
            distance < DropTargetGeometry.magneticRadius
                ? .insideMagneticRange : .hovering
        return candidateURLs(sender).isEmpty ? [] : .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        appState?.dragState = .cancelled
        pointerTracker?.cancel()
        onInteractionChanged?()
        appState?.windowController?.setDragOverlayVisible(false)
        appState?.windowController?.endForegroundDragPreview()
        dragVelocityTracker.reset()
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let point = convert(sender.draggingLocation, from: nil)
        let distance = hypot(point.x - bounds.midX, point.y - bounds.midY)
        guard distance < DropTargetGeometry.dropRadius else { return false }
        if case .success = validator.validate(candidateURLs(sender)) { return true }
        return false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let result = validator.validate(candidateURLs(sender))
        guard case .success(let urls) = result, let appState else {
            appState?.dragState = .failed
            appState?.windowController?.endForegroundDragPreview()
            return false
        }
        // Capture icon/name metadata while source URLs still exist. These
        // application-owned snapshots remain renderable after Finder hands off.
        let visualProxies = urls.compactMap(DragVisualProxy.init)
        let localRelease = convert(sender.draggingLocation, from: nil)
        let windowRelease = convert(localRelease, to: nil)
        let release = DragReleaseKinematics(
            position: window.map {
                $0.convertPoint(toScreen: windowRelease)
            } ?? NSEvent.mouseLocation,
            velocity: dragVelocityTracker.latest.velocity,
            timestamp: ProcessInfo.processInfo.systemUptime
        )
        // This is the first filesystem-mutating point: AppKit has accepted the
        // drop and the user has released the mouse.
        appState.dragState = .dropAccepted
        guard DropTransactionGate.mayMutateFilesystem(
            state: appState.dragState,
            userReleasedMouse: true,
            appKitAcceptedDrop: true
        ) else { return false }
        Task {
            appState.dragState = .movingToTrash
            let results = await appState.trashManager.moveToTrash(urls)
            let succeeded = results.compactMap { url, result -> URL? in
                if case .success = result { return url }
                return nil
            }
            let failures = results.compactMap { url, result -> String? in
                if case .failure(let error) = result {
                    return "\(url.lastPathComponent): \(error.localizedDescription)"
                }
                return nil
            }
            // The Finder-owned direct image remains authoritative until the
            // transaction resolves. Only now remove the reversible optical
            // foreground source before committed matter or rejection begins.
            pointerTracker?.cancel()
            onInteractionChanged?()
            appState.windowController?.endForegroundDragPreview()
            var visualEndDelay: TimeInterval = 0
            if !succeeded.isEmpty {
                let successfulSet = Set(succeeded.map(\.standardizedFileURL))
                let successfulProxies = visualProxies.filter {
                    successfulSet.contains($0.sourceURL.standardizedFileURL)
                }
                appState.dragState = .consuming
                visualEndDelay = max(
                    visualEndDelay,
                    appState.windowController?.beginConsumption(
                        proxies: successfulProxies,
                        totalCount: succeeded.count,
                        release: release
                    ) ?? 0
                )
            }
            let failedSet = Set(
                results.compactMap { url, result -> URL? in
                    if case .failure = result { return url.standardizedFileURL }
                    return nil
                }
            )
            let failedProxies = visualProxies.filter {
                failedSet.contains($0.sourceURL.standardizedFileURL)
            }
            if !failedProxies.isEmpty {
                let rejectionDelay = visualEndDelay > 0
                    ? visualEndDelay + 0.04 : 0
                visualEndDelay = max(
                    visualEndDelay,
                    appState.windowController?.beginEjection(
                        proxies: failedProxies,
                        delay: rejectionDelay
                    ) ?? 0
                )
            }
            if failures.isEmpty {
                appState.dragState = .completed
            } else {
                appState.dragState = .failed
                appState.lastError = failures.joined(separator: "\n")
            }
            appState.refreshTrash()
            if visualEndDelay > 0 {
                appState.windowController?.hideDragOverlay(
                    after: visualEndDelay
                )
            } else {
                appState.windowController?.setDragOverlayVisible(false)
            }
        }
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        if appState?.dragState != .dropAccepted &&
            appState?.dragState != .movingToTrash {
            pointerTracker?.cancel()
            onInteractionChanged?()
            appState?.windowController?.endForegroundDragPreview()
        }
        dragVelocityTracker.reset()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let appState else { return nil }
        let menu = NSMenu()
        let settings = NSMenuItem(
            title: appState.text("Settings…", "设置…"),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settings.keyEquivalentModifierMask = .command
        settings.target = self
        menu.addItem(settings)
        if appState.desktopCaptureState != .active {
            let liveDesktop = NSMenuItem(
                title: appState.text(
                    "Enable Live Desktop Lensing…",
                    "启用实时桌面引力透镜…"
                ),
                action: #selector(enableLiveDesktopLensing),
                keyEquivalent: ""
            )
            liveDesktop.target = self
            menu.addItem(liveDesktop)
        }
        menu.addItem(.separator())
        for mode in DisplayMode.allCases {
            let item = NSMenuItem(
                title: mode.title(language: appState.language),
                action: #selector(changeDisplayMode(_:)),
                keyEquivalent: ""
            )
            item.representedObject = mode.rawValue
            item.state = appState.displayMode == mode ? .on : .off
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let lock = NSMenuItem(
            title: appState.positionLocked
                ? appState.text("Unlock Position", "解除位置锁定")
                : appState.text("Lock Position", "锁定位置"),
            action: #selector(togglePositionLock),
            keyEquivalent: ""
        )
        lock.target = self
        menu.addItem(lock)
        menu.addItem(.separator())
        let empty = NSMenuItem(
            title: appState.text("Empty Trash…", "清空废纸篓…"),
            action: #selector(emptyTrash),
            keyEquivalent: ""
        )
        empty.target = self
        menu.addItem(empty)
        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: appState.text(
                "Quit BlackHole Trash",
                "退出 BlackHole Trash"
            ),
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quit.keyEquivalentModifierMask = .command
        quit.target = self
        menu.addItem(quit)
        return menu
    }

    @objc private func changeDisplayMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = DisplayMode(rawValue: raw) else { return }
        appState?.setDisplayMode(mode)
    }

    @objc private func emptyTrash() { appState?.emptyTrash() }

    @objc private func openSettings() { appState?.openSettings() }

    @objc private func quitApplication() { NSApp.terminate(nil) }

    @objc private func enableLiveDesktopLensing() {
        appState?.setBackgroundMode(.liveDesktop)
    }

    @objc private func togglePositionLock() {
        guard let appState else { return }
        appState.setPositionLocked(!appState.positionLocked)
    }

    private func candidateURLs(_ sender: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true
        ]
        return sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: options
        ) as? [URL] ?? []
    }

    private func updateDrag(_ sender: NSDraggingInfo) {
        let location = convert(sender.draggingLocation, from: nil)
        dragVelocityTracker.record(
            location,
            at: ProcessInfo.processInfo.systemUptime
        )
        updatePointer(location: location, external: true)
    }

    private func updatePointer(location: CGPoint, external: Bool) {
        pointerTracker?.update(
            position: location,
            center: CGPoint(x: bounds.midX, y: bounds.midY),
            radius: min(bounds.width, bounds.height) * 0.48,
            external: external
        )
        onInteractionChanged?()
    }
}
