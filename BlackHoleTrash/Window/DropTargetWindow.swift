import AppKit

enum DropTargetGeometry {
    // The visible photon ring is wider than the 124-point commit zone.
    // Keep right-click and position dragging reachable on the ring while the
    // smaller drop radius remains authoritative for destructive acceptance.
    static let side: CGFloat = 240
    static let dropRadius: CGFloat = 62
    static let magneticRadius: CGFloat = 104
}

final class DropTargetWindow: NSPanel {
    init(frame: NSRect, screen: NSScreen) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        colorSpace = screen.colorSpace ?? .sRGB
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        level = .desktopVisual + 1
    }
}
