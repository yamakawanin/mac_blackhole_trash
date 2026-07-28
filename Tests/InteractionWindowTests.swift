import AppKit
import XCTest
@testable import BlackHoleTrash

final class InteractionWindowTests: XCTestCase {
    func testBlackHoleContextMenuOffersQuitAction() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent(
                "BlackHoleTrash/DragDrop/DragDropView.swift"
            ),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains("\"Quit BlackHole Trash\""))
        XCTAssertTrue(source.contains("\"退出 BlackHole Trash\""))
        XCTAssertTrue(source.contains("#selector(quitApplication)"))
        XCTAssertTrue(source.contains("NSApp.terminate(nil)"))
    }

    @MainActor
    func testDropWindowAcceptsMouseMovementWithoutActivation() throws {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            throw XCTSkip("No display is available")
        }
        let window = DropTargetWindow(
            frame: CGRect(x: 0, y: 0, width: 150, height: 150),
            screen: screen
        )

        XCTAssertTrue(window.acceptsMouseMovedEvents)
        XCTAssertFalse(window.ignoresMouseEvents)
        XCTAssertTrue(window.styleMask.contains(.nonactivatingPanel))
    }

    @MainActor
    func testUnlockedTargetRemainsVisuallyInvisible() {
        let view = DragDropView(
            frame: CGRect(x: 0, y: 0, width: 150, height: 150)
        )

        view.isPositionLocked = false

        XCTAssertEqual(view.layer?.borderWidth, 0)
        XCTAssertEqual(view.layer?.shadowOpacity, 0)
        XCTAssertEqual(view.layer?.backgroundColor, NSColor.clear.cgColor)
        XCTAssertTrue(view.acceptsFirstMouse(for: nil))
    }

    func testInteractiveWindowCoversPhotonRingWithoutExpandingCommitZone() {
        XCTAssertGreaterThanOrEqual(
            DropTargetGeometry.side,
            DropTargetGeometry.magneticRadius * 2
        )
        XCTAssertLessThan(
            DropTargetGeometry.dropRadius,
            DropTargetGeometry.magneticRadius
        )
    }

    func testDisplayAndBackgroundModesHaveBothLanguages() {
        XCTAssertEqual(
            DisplayMode.alwaysOnTop.title(language: .english),
            "Always on Top"
        )
        XCTAssertEqual(
            DisplayMode.alwaysOnTop.title(language: .simplifiedChinese),
            "始终置顶"
        )
        XCTAssertEqual(
            BackgroundMode.liveDesktop.title(language: .english),
            "Live Desktop"
        )
        XCTAssertEqual(
            BackgroundMode.liveDesktop.title(language: .simplifiedChinese),
            "实时桌面"
        )
    }

    @MainActor
    func testMouseEnteringTargetUpdatesRendererInteraction() throws {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            throw XCTSkip("No display is available")
        }
        let window = DropTargetWindow(
            frame: CGRect(x: 0, y: 0, width: 150, height: 150),
            screen: screen
        )
        let view = DragDropView(
            frame: CGRect(x: 0, y: 0, width: 150, height: 150)
        )
        let tracker = PointerInteractionTracker()
        var callbackCount = 0
        view.pointerTracker = tracker
        view.onInteractionChanged = { callbackCount += 1 }
        window.contentView = view

        guard let event = NSEvent.mouseEvent(
            with: .mouseMoved,
            location: CGPoint(x: 75, y: 75),
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 0,
            pressure: 0
        ) else {
            return XCTFail("Could not construct pointer event")
        }

        view.mouseEntered(with: event)

        XCTAssertEqual(tracker.sample.influence, 1, accuracy: 0.001)
        XCTAssertEqual(callbackCount, 1)
    }

    @MainActor
    func testContextMenuStartsWithLocalizedSettingsAction() {
        let defaults = UserDefaults.standard
        let originalLanguage = defaults.object(forKey: "appLanguage")
        defer {
            if let originalLanguage {
                defaults.set(originalLanguage, forKey: "appLanguage")
            } else {
                defaults.removeObject(forKey: "appLanguage")
            }
        }
        let state = AppState()
        state.language = .simplifiedChinese
        let view = DragDropView(
            frame: CGRect(x: 0, y: 0, width: 150, height: 150)
        )
        view.appState = state

        let menu = view.menu(for: NSEvent())

        XCTAssertEqual(menu?.items.first?.title, "设置…")
        XCTAssertEqual(
            menu?.items.first?.action,
            NSSelectorFromString("openSettings")
        )
        XCTAssertEqual(menu?.items.dropFirst().first?.title, "启用实时桌面引力透镜…")
        XCTAssertEqual(
            menu?.items.dropFirst().first?.action,
            NSSelectorFromString("enableLiveDesktopLensing")
        )
    }
}
