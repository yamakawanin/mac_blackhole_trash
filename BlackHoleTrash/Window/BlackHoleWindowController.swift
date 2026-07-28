import AppKit
import MetalKit
import UniformTypeIdentifiers

@MainActor
final class BlackHoleWindowController: NSObject {
    struct DisplayWindows {
        let screen: NSScreen
        let overlay: VisualOverlayWindow
        let dropTarget: DropTargetWindow
        let metalView: BlackHoleMetalView
        let renderer: MetalRenderer
        let dragView: DragDropView
        let pointer: PointerInteractionTracker
        let captureManager: ScreenCaptureManager
        let diagnosticsView: DiagnosticsOverlayView
        let motion: BlackHoleMotionController
    }

    private let appState: AppState
    private let positionStore = WindowPositionStore()
    private let consumption = ConsumptionAnimator()
    private var displays: [DisplayWindows] = []
    private var captureStates: [CGDirectDisplayID: DesktopCaptureState] = [:]
    private var screenObserver: NSObjectProtocol?
    private var motionTimer: Timer?

    init(appState: AppState) {
        self.appState = appState
        super.init()
        appState.windowController = self
    }

    func install() {
        rebuildDisplays()
        if ProcessInfo.processInfo.environment[
            "BLACKHOLE_DIAGNOSTIC_LIVE_DESKTOP"
        ] == "1" {
            // Runtime verification only. This does not persist or alter the
            // user's capture preference.
            Task { await setDesktopCaptureEnabled(true) }
        }
        #if DEBUG
        if ProcessInfo.processInfo.environment[
            "BLACKHOLE_DIAGNOSTIC_ABSORPTION"
        ] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                [weak self] in
                guard let self else { return }
                self.setDragOverlayVisible(true)
                let release = self.displays.first.map {
                    DragReleaseKinematics(
                        position: CGPoint(
                            x: $0.dropTarget.frame.midX - 86,
                            y: $0.dropTarget.frame.midY + 32
                        ),
                        velocity: CGVector(dx: 190, dy: -45),
                        timestamp: ProcessInfo.processInfo.systemUptime
                    )
                }
                let duration = self.beginConsumption(
                    proxies: self.simulatedProxies(count: 3),
                    totalCount: 3,
                    release: release
                )
                self.hideDragOverlay(after: duration)
            }
        }
        #endif
        motionTimer = Timer.scheduledTimer(
            withTimeInterval: 1.0 / 30.0,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in self?.updateAutonomousMotion() }
        }
        if let motionTimer {
            RunLoop.main.add(motionTimer, forMode: .common)
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuildDisplays() }
        }
    }

    func tearDown() {
        motionTimer?.invalidate()
        motionTimer = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        let captureManagers = displays.map(\.captureManager)
        Task {
            for manager in captureManagers { await manager.stop() }
        }
        displays.forEach {
            $0.overlay.close()
            $0.dropTarget.close()
        }
        displays.removeAll()
    }

    func rebuildDisplays() {
        let oldCaptureManagers = displays.map(\.captureManager)
        Task {
            for manager in oldCaptureManagers { await manager.stop() }
        }
        displays.forEach {
            $0.overlay.close()
            $0.dropTarget.close()
        }
        displays = NSScreen.screens.compactMap(makeDisplayWindows)
        applyDisplayMode()
        updateRenderState()
        displays.forEach(updateCaptureUV)
        if appState.desktopCaptureEnabled {
            Task { await setDesktopCaptureEnabled(true) }
        }
    }

    private func makeDisplayWindows(screen: NSScreen) -> DisplayWindows? {
        let overlay = VisualOverlayWindow(screen: screen)
        let center = positionStore.position(for: screen)
        let displayNumber = (
            screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber
        )?.uint64Value ?? 1
        let motion = BlackHoleMotionController(
            center: center,
            seed: displayNumber &* 0x9e3779b97f4a7c15
        )
        let localSize = CGSize(width: 600, height: 600)
        let metalView = BlackHoleMetalView(
            frame: NSRect(
                x: center.x - screen.frame.minX - localSize.width / 2,
                y: center.y - screen.frame.minY - localSize.height / 2,
                width: localSize.width,
                height: localSize.height
            )
        )
        metalView.autoresizingMask = []
        metalView.layer?.isOpaque = false
        overlay.contentView = NSView(
            frame: NSRect(origin: .zero, size: screen.frame.size)
        )
        overlay.contentView?.wantsLayer = true
        overlay.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        overlay.contentView?.addSubview(metalView)
        let diagnosticsView = DiagnosticsOverlayView(
            frame: NSRect(
                x: metalView.frame.minX,
                y: metalView.frame.maxY - 238,
                width: 460,
                height: 230
            )
        )
        diagnosticsView.isHidden = !appState.rendererSettings.diagnosticsEnabled
        overlay.contentView?.addSubview(diagnosticsView)
        guard let renderer = MetalRenderer(
            view: metalView,
            outputColorSpace: screen.colorSpace?.cgColorSpace
        ) else { return nil }
        renderer.cursorPositionProvider = { [weak overlay, weak metalView] in
            guard let overlay, let metalView, let contentView = overlay.contentView
            else { return nil }
            let overlayPoint = overlay.convertPoint(
                fromScreen: NSEvent.mouseLocation
            )
            let point = metalView.convert(overlayPoint, from: contentView)
            guard metalView.bounds.insetBy(dx: -64, dy: -64).contains(point)
            else { return nil }
            return CGPoint(
                x: point.x / max(metalView.bounds.width, 1),
                y: 1 - point.y / max(metalView.bounds.height, 1)
            )
        }
        guard let metalDevice = metalView.device else { return nil }
        let captureManager = ScreenCaptureManager(device: metalDevice)
        renderer.captureTextureProvider = { [weak captureManager] in
            captureManager?.textureBridge.latestTexture()
        }
        if appState.backgroundMode == .selectedImage {
            renderer.loadSelectedImage(appState.selectedImageURL)
        }
        renderer.onDiagnostics = { [weak self, weak diagnosticsView, weak metalView] value in
            guard let self, let diagnosticsView, let metalView else { return }
            diagnosticsView.update(
                value,
                trash: self.appState.statistics,
                activeBounds: metalView.frame
            )
        }

        let dropSide = DropTargetGeometry.side
        let dropRect = NSRect(
            x: center.x - dropSide / 2,
            y: center.y - dropSide / 2,
            width: dropSide,
            height: dropSide
        )
        let dropTarget = DropTargetWindow(frame: dropRect, screen: screen)
        let dragView = DragDropView(frame: NSRect(origin: .zero, size: dropRect.size))
        let pointer = PointerInteractionTracker()
        dragView.appState = appState
        dragView.pointerTracker = pointer
        dragView.isPositionLocked = appState.positionLocked
        dragView.onMove = { [weak self] screenPoint, finished in
            self?.moveBlackHole(on: screen, to: screenPoint, finished: finished)
        }
        dragView.onInteractionChanged = {
            [weak self, weak renderer, weak pointer] in
            guard let self, var sample = pointer?.sample else {
                renderer?.interaction = PointerSample()
                return
            }
            let currentScreen = dropTarget.convertPoint(toScreen: sample.current)
            let previousScreen = dropTarget.convertPoint(toScreen: sample.previous)
            let currentOverlay = overlay.convertPoint(fromScreen: currentScreen)
            let previousOverlay = overlay.convertPoint(fromScreen: previousScreen)
            sample.current = metalView.convert(
                currentOverlay,
                from: overlay.contentView
            )
            sample.previous = metalView.convert(
                previousOverlay,
                from: overlay.contentView
            )
            sample.echo0 = self.convertInteractionPoint(
                sample.echo0,
                dropTarget: dropTarget,
                overlay: overlay,
                metalView: metalView
            )
            sample.echo1 = self.convertInteractionPoint(
                sample.echo1,
                dropTarget: dropTarget,
                overlay: overlay,
                metalView: metalView
            )
            sample.echo2 = self.convertInteractionPoint(
                sample.echo2,
                dropTarget: dropTarget,
                overlay: overlay,
                metalView: metalView
            )
            renderer?.interaction = sample
            metalView.isPaused = false
            metalView.preferredFramesPerSecond = self.preferredFrameRate(
                for: screen,
                active: sample.influence > 0
            )
        }
        dropTarget.contentView = dragView
        overlay.orderFrontRegardless()
        dropTarget.orderFrontRegardless()
        return DisplayWindows(
            screen: screen,
            overlay: overlay,
            dropTarget: dropTarget,
            metalView: metalView,
            renderer: renderer,
            dragView: dragView,
            pointer: pointer
            ,
            captureManager: captureManager
            ,
            diagnosticsView: diagnosticsView,
            motion: motion
        )
    }

    private func convertInteractionPoint(
        _ point: CGPoint,
        dropTarget: DropTargetWindow,
        overlay: VisualOverlayWindow,
        metalView: BlackHoleMetalView
    ) -> CGPoint {
        let screenPoint = dropTarget.convertPoint(toScreen: point)
        let overlayPoint = overlay.convertPoint(fromScreen: screenPoint)
        return metalView.convert(overlayPoint, from: overlay.contentView)
    }

    func updateRenderState() {
        for display in displays {
            display.renderer.normalizedMass = appState.normalizedMass
            display.renderer.settings = appState.rendererSettings
            display.renderer.reduceMotion = appState.reduceMotion
            display.diagnosticsView.isHidden =
                !appState.rendererSettings.diagnosticsEnabled
            resizeActiveBounds(for: display)
            updateDrawableScale(for: display)
            if appState.rendererSettings.cursorAfterimageEnabled,
               appState.displayMode != .duringDrag {
                display.metalView.preferredFramesPerSecond =
                    preferredFrameRate(
                        for: display.screen,
                        active: true
                    )
            }
        }
    }

    private func preferredFrameRate(
        for screen: NSScreen,
        active: Bool
    ) -> Int {
        let selected =
            appState.rendererSettings.qualityPreset.preferredFramesPerSecond
        let displayMaximum = max(screen.maximumFramesPerSecond, 30)
        return active
            ? min(selected, displayMaximum)
            : min(selected, 30)
    }

    func applyPositionLock() {
        displays.forEach { $0.dragView.isPositionLocked = appState.positionLocked }
    }

    private func moveBlackHole(on screen: NSScreen, to requested: CGPoint, finished: Bool) {
        guard !appState.positionLocked,
              let display = displays.first(where: { $0.screen === screen })
        else { return }
        let center = positionStore.constrained(requested, to: screen)
        if !finished {
            display.motion.beginUserDrag()
            display.motion.setUserDraggedCenter(center)
        } else {
            display.motion.setUserDraggedCenter(center)
            display.motion.finishUserDrag(
                at: ProcessInfo.processInfo.systemUptime
            )
        }
        placeBlackHole(
            display,
            at: center,
            save: finished,
            resetHistory: finished
        )
    }

    private func placeBlackHole(
        _ display: DisplayWindows,
        at center: CGPoint,
        save: Bool,
        resetHistory: Bool
    ) {
        let local = CGPoint(
            x: center.x - display.screen.frame.minX,
            y: center.y - display.screen.frame.minY
        )
        display.dropTarget.setFrameOrigin(
            CGPoint(
                x: center.x - DropTargetGeometry.side / 2,
                y: center.y - DropTargetGeometry.side / 2
            )
        )
        display.metalView.setFrameOrigin(
            CGPoint(
                x: local.x - display.metalView.frame.width / 2,
                y: local.y - display.metalView.frame.height / 2
            )
        )
        display.diagnosticsView.setFrameOrigin(
            CGPoint(
                x: display.metalView.frame.minX,
                y: display.metalView.frame.maxY -
                    display.diagnosticsView.frame.height - 8
            )
        )
        if save {
            positionStore.save(center, for: display.screen)
        }
        if resetHistory {
            display.renderer.resetTemporalHistory()
        }
        updateCaptureUV(for: display)
    }

    private func updateAutonomousMotion() {
        guard !displays.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let active = displays.first(where: {
            $0.renderer.interaction.externalDragActive ||
            $0.renderer.fileAbsorption != nil
        }) ?? displays.first(where: {
            $0.screen.frame.contains(NSEvent.mouseLocation)
        }) ?? displays[0]

        for display in displays {
            guard display.screen === active.screen else { continue }
            if display.renderer.fileAbsorption != nil {
                if display.motion.state != .absorbing {
                    display.motion.beginAbsorption()
                }
            } else if display.motion.state == .absorbing {
                display.motion.finishAbsorption(at: now)
            }
            let effectMargin = min(
                max(display.metalView.frame.width * 0.20, 90),
                180
            )
            let safeRegion = display.screen.visibleFrame.insetBy(
                dx: effectMargin,
                dy: effectMargin
            )
            let externalPosition: CGPoint? = {
                guard display.renderer.interaction.externalDragActive else {
                    return nil
                }
                // AppKit's drag callbacks and NSEvent share global point
                // coordinates here. Do not reinterpret Metal-view points as
                // DropTargetWindow-local coordinates.
                return NSEvent.mouseLocation
            }()
            let snapshot = display.motion.update(
                at: now,
                safeRegion: safeRegion,
                enabled: appState.rendererSettings.autonomousMovementEnabled,
                positionLocked: appState.positionLocked,
                speed: appState.rendererSettings.movementSpeedPreset
                    .pointsPerSecond,
                externalDragPosition: externalPosition,
                dropRadius: DropTargetGeometry.dropRadius,
                isHovering: appState.dragState == .insideDropZone ||
                    appState.dragState == .insideMagneticRange
            )
            display.diagnosticsView.updateMotion(
                snapshot,
                safeRegion: safeRegion,
                visualCenter: CGPoint(
                    x: display.screen.frame.minX + display.metalView.frame.midX,
                    y: display.screen.frame.minY + display.metalView.frame.midY
                ),
                dropTargetCenter: CGPoint(
                    x: display.dropTarget.frame.midX,
                    y: display.dropTarget.frame.midY
                )
            )
            guard snapshot.state != .locked &&
                    snapshot.state != .userDragging else { continue }
            placeBlackHole(
                display,
                at: snapshot.logicalCenter,
                save: false,
                // The active crop moves across the captured desktop even
                // though the black hole remains at local UV 0.5. Reject stale
                // TAA rather than leaving an unrelated desktop ghost.
                resetHistory: true
            )
        }
    }

    private func updateDrawableScale(for display: DisplayWindows) {
        let scale = CGFloat(appState.rendererSettings.internalRenderScale)
        let backing = display.screen.backingScaleFactor
        display.metalView.autoResizeDrawable = false
        display.metalView.drawableSize = CGSize(
            width: max(1, display.metalView.bounds.width * backing * scale),
            height: max(1, display.metalView.bounds.height * backing * scale)
        )
    }

    private func resizeActiveBounds(for display: DisplayWindows) {
        let settings = appState.rendererSettings
        let maximum = min(display.screen.frame.width, display.screen.frame.height)
        let side = ActiveRenderBoundsModel.sideLength(
            holeRadius: settings.holeRadius,
            diskOuter: settings.diskOuter,
            maximumSide: maximum
        )
        guard abs(display.metalView.frame.width - side) > 1 else { return }
        let dropCenter = CGPoint(
            x: display.dropTarget.frame.midX - display.screen.frame.minX,
            y: display.dropTarget.frame.midY - display.screen.frame.minY
        )
        display.metalView.frame = NSRect(
            x: dropCenter.x - side / 2,
            y: dropCenter.y - side / 2,
            width: side,
            height: side
        )
        display.diagnosticsView.setFrameOrigin(
            CGPoint(
                x: display.metalView.frame.minX,
                y: display.metalView.frame.maxY -
                    display.diagnosticsView.frame.height - 8
            )
        )
        display.renderer.resetTemporalHistory()
        updateCaptureUV(for: display)
    }

    private func updateCaptureUV(for display: DisplayWindows) {
        let overlaySize = display.overlay.contentView?.bounds.size ?? display.screen.frame.size
        guard overlaySize.width > 0, overlaySize.height > 0 else { return }
        let frame = display.metalView.frame
        display.renderer.captureUVRect = CGRect(
            x: frame.minX / overlaySize.width,
            y: 1 - frame.maxY / overlaySize.height,
            width: frame.width / overlaySize.width,
            height: frame.height / overlaySize.height
        )
    }

    func setDesktopCaptureEnabled(_ enabled: Bool) async {
        if !enabled {
            for display in displays { await display.captureManager.stop() }
            await MainActor.run {
                captureStates.removeAll()
                appState.desktopCaptureState = .disabled
            }
            return
        }
        var activeCount = 0
        var lastError: Error?
        for display in displays {
            updateCaptureUV(for: display)
            guard let number = display.screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber else { continue }
            let displayID = number.uint32Value
            captureStates[displayID] = .requestingPermission
            display.captureManager.onStateChange = { [weak self] state in
                Task { @MainActor in
                    self?.handleCaptureState(state, displayID: displayID)
                }
            }
            do {
                try await display.captureManager.start(
                    displayID: displayID,
                    backingScale: display.screen.backingScaleFactor
                )
                activeCount += 1
            } catch {
                lastError = error
            }
        }
        if activeCount == 0 {
            appState.desktopCaptureEnabled = false
            appState.desktopCaptureState =
                CapturePresentationPolicy.stateAfterStartFailure(
                    permissionPreflightPassed:
                        CGPreflightScreenCaptureAccess(),
                    message: lastError?.localizedDescription
                )
        } else {
            appState.desktopCaptureState = .requestingPermission
        }
    }

    private func handleCaptureState(
        _ state: DesktopCaptureState,
        displayID: CGDirectDisplayID
    ) {
        captureStates[displayID] = state
        if captureStates.values.contains(.active) {
            appState.desktopCaptureState = .active
        } else if captureStates.values.contains(.requestingPermission) {
            appState.desktopCaptureState = .requestingPermission
        } else if captureStates.values.contains(.restartRequired) {
            appState.desktopCaptureState = .restartRequired
        } else if let failure = captureStates.values.first(where: {
            if case .failed = $0 { return true }
            return false
        }) {
            appState.desktopCaptureState = failure
        } else if captureStates.values.contains(.denied) {
            appState.desktopCaptureState = .denied
        } else {
            appState.desktopCaptureState = .disabled
        }
        guard state == .active else { return }
        displays.first {
            ($0.screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber)?.uint32Value == displayID
        }?.renderer.resetTemporalHistory()
    }

    func setSelectedImage(_ url: URL?) {
        displays.forEach { $0.renderer.loadSelectedImage(url) }
    }

    func applyBackgroundMode() {
        displays.forEach {
            $0.renderer.resetTemporalHistory()
        }
    }

    func applyDisplayMode() {
        for display in displays {
            switch appState.displayMode {
            case .desktopOnly:
                display.overlay.level = .desktopVisual + 1
                display.dropTarget.level = .desktopVisual + 2
                display.overlay.alphaValue = 1
                display.metalView.isPaused = false
            case .alwaysOnTop:
                display.overlay.level = .floating
                display.dropTarget.level = .floating + 1
                display.overlay.alphaValue = 1
                display.metalView.isPaused = false
            case .duringDrag:
                display.overlay.level = .desktopVisual + 1
                display.dropTarget.level = .desktopVisual + 2
                display.overlay.alphaValue = 0
                display.metalView.isPaused = true
            }
            display.overlay.orderFrontRegardless()
            display.dropTarget.orderFrontRegardless()
        }
    }

    func setDragOverlayVisible(_ visible: Bool) {
        guard appState.displayMode == .duringDrag else { return }
        displays.forEach { $0.metalView.isPaused = !visible }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = visible ? 0.12 : 0.2
            displays.forEach { $0.overlay.animator().alphaValue = visible ? 1 : 0 }
        }
        if appState.desktopCaptureEnabled {
            Task { await setDesktopCaptureEnabled(visible) }
        }
    }

    func beginForegroundDragPreview(proxies: [DragVisualProxy]) {
        guard !proxies.isEmpty else { return }
        displays.forEach {
            $0.renderer.loadProxyIcons(proxies)
            $0.renderer.resetTemporalHistory()
        }
    }

    func endForegroundDragPreview() {
        displays.forEach {
            $0.renderer.clearProxyIcons()
            $0.renderer.resetTemporalHistory()
        }
    }

    @discardableResult
    func beginConsumption(
        proxies: [DragVisualProxy],
        totalCount: Int,
        release: DragReleaseKinematics? = nil
    ) -> TimeInterval {
        consumption.begin(itemCount: totalCount)
        let duration = (consumption.event?.duration ?? 0.8) *
            TimeInterval(appState.rendererSettings.absorptionDurationMultiplier)
        displays.forEach { display in
            display.renderer.resetTemporalHistory()
            display.renderer.loadProxyIcons(proxies)
            display.renderer.consumption = consumption.event
            let bounds = display.metalView.bounds
            let sample = display.renderer.interaction
            let releasePoint: CGPoint
            if let release {
                let overlayPoint = display.overlay.convertPoint(
                    fromScreen: release.position
                )
                releasePoint = display.metalView.convert(
                    overlayPoint,
                    from: display.overlay.contentView
                )
            } else {
                releasePoint = sample.current
            }
            let source = SIMD2<Float>(
                Float(releasePoint.x / max(bounds.width, 1)),
                Float(1 - releasePoint.y / max(bounds.height, 1))
            )
            let releaseVelocity = release?.velocity ?? sample.velocity
            let velocity = SIMD2<Float>(
                Float(releaseVelocity.dx / max(bounds.width, 1)),
                Float(-releaseVelocity.dy / max(bounds.height, 1))
            )
            if let event = consumption.event,
               appState.absorptionAnimationEnabled,
               release.map({ candidate in
                   display.screen.frame.contains(candidate.position)
               }) ?? true {
                display.renderer.fileAbsorption = FileAbsorptionEvent(
                    startTime: event.startTime,
                    itemCount: totalCount,
                    sourcePosition: source,
                    inheritedVelocity: velocity,
                    duration: duration
                )
                display.motion.beginAbsorption()
            } else {
                display.renderer.fileAbsorption = nil
            }
            display.metalView.isPaused = false
            display.metalView.preferredFramesPerSecond =
                preferredFrameRate(for: display.screen, active: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.08) { [weak self] in
            self?.displays.forEach {
                $0.renderer.consumption = nil
                $0.renderer.fileAbsorption = nil
                $0.renderer.clearProxyIcons()
                $0.renderer.resetTemporalHistory()
                $0.metalView.preferredFramesPerSecond =
                    self?.preferredFrameRate(for: $0.screen, active: false) ?? 30
                $0.metalView.isPaused =
                    self?.appState.displayMode == .duringDrag
                if $0.motion.state == .absorbing {
                    $0.motion.finishAbsorption(
                        at: ProcessInfo.processInfo.systemUptime
                    )
                }
            }
        }
        return duration + 0.08
    }

    @discardableResult
    func beginEjection(
        proxies: [DragVisualProxy],
        delay: TimeInterval = 0
    ) -> TimeInterval {
        guard !proxies.isEmpty else { return 0 }
        let totalDuration = delay + EjectionEvent(
            startTime: 0,
            itemCount: proxies.count
        ).duration + 0.08
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.beginEjection(proxies: proxies)
            }
            return totalDuration
        }
        let event = EjectionEvent(
            startTime: ProcessInfo.processInfo.systemUptime,
            itemCount: proxies.count
        )
        displays.forEach {
            $0.renderer.resetTemporalHistory()
            $0.renderer.loadProxyIcons(proxies)
            $0.renderer.ejection = event
            $0.metalView.isPaused = false
            $0.metalView.preferredFramesPerSecond =
                preferredFrameRate(for: $0.screen, active: true)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + event.duration + 0.08) {
            [weak self] in
            self?.displays.forEach {
                $0.renderer.ejection = nil
                $0.renderer.clearProxyIcons()
                $0.metalView.preferredFramesPerSecond =
                    self?.preferredFrameRate(for: $0.screen, active: false) ?? 30
                $0.metalView.isPaused =
                    self?.appState.displayMode == .duringDrag
            }
        }
        return totalDuration
    }

    func hideDragOverlay(after delay: TimeInterval) {
        guard appState.displayMode == .duringDrag else { return }
        DispatchQueue.main.asyncAfter(
            deadline: .now() + max(delay, 0)
        ) { [weak self] in
            self?.setDragOverlayVisible(false)
        }
    }

    func beginCollapse() {
        let now = ProcessInfo.processInfo.systemUptime
        displays.forEach {
            $0.renderer.resetTemporalHistory()
            $0.renderer.collapseStart = now
            $0.metalView.isPaused = false
            $0.metalView.preferredFramesPerSecond =
                preferredFrameRate(for: $0.screen, active: true)
        }
    }

    func completeCollapse(success: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        if success {
            displays.forEach {
                $0.renderer.burstStart = now
                $0.renderer.resetTemporalHistory()
            }
        } else {
            displays.forEach {
                $0.renderer.collapseStart = nil
                $0.renderer.burstStart = nil
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.displays.forEach {
                $0.renderer.collapseStart = nil
                $0.renderer.burstStart = nil
                $0.metalView.preferredFramesPerSecond =
                    self?.preferredFrameRate(for: $0.screen, active: false) ?? 30
                $0.metalView.isPaused =
                    self?.appState.displayMode == .duringDrag
            }
        }
    }

    #if DEBUG
    func simulateExternalDrag(cancelAfter: TimeInterval?) {
        let now = ProcessInfo.processInfo.systemUptime
        displays.forEach {
            let point = CGPoint(
                x: $0.metalView.bounds.midX - 92,
                y: $0.metalView.bounds.midY + 34
            )
            $0.renderer.interaction = PointerSample(
                current: point,
                previous: CGPoint(x: point.x - 14, y: point.y + 4),
                velocity: CGVector(dx: 220, dy: -40),
                echo0: point,
                echo1: CGPoint(x: point.x - 8, y: point.y + 2),
                echo2: CGPoint(x: point.x - 15, y: point.y + 5),
                influence: 0.82,
                changedAt: now,
                externalDragActive: true
            )
            $0.metalView.isPaused = false
            $0.metalView.preferredFramesPerSecond =
                preferredFrameRate(for: $0.screen, active: true)
        }
        setDragOverlayVisible(true)
        guard let cancelAfter else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + cancelAfter) { [weak self] in
            self?.appState.dragState = .cancelled
            self?.displays.forEach {
                $0.renderer.interaction = PointerSample()
                $0.metalView.preferredFramesPerSecond =
                    self?.preferredFrameRate(for: $0.screen, active: false) ?? 30
            }
            self?.setDragOverlayVisible(false)
        }
    }

    func simulateSuccessfulDrop(itemCount: Int) {
        beginConsumption(
            proxies: simulatedProxies(count: itemCount),
            totalCount: itemCount
        )
    }

    func simulateFailedDrop(itemCount: Int) {
        beginEjection(proxies: simulatedProxies(count: itemCount))
    }

    private func simulatedProxies(count: Int) -> [DragVisualProxy] {
        let fileIcon = NSWorkspace.shared.icon(for: .plainText)
        let folderIcon = NSWorkspace.shared.icon(for: .folder)
        return (0..<min(max(count, 1), 12)).map { index in
            DragVisualProxy(
                simulatedName: index.isMultiple(of: 3)
                    ? "Debug Folder \(index + 1)"
                    : "Debug File \(index + 1).txt",
                icon: index.isMultiple(of: 3) ? folderIcon.copy() as! NSImage :
                    fileIcon.copy() as! NSImage,
                isDirectory: index.isMultiple(of: 3)
            )
        }
    }
    #endif
}
