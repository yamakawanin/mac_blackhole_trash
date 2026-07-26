import AppKit

struct WindowPositionStore {
    func key(for screen: NSScreen) -> String {
        let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return "blackHolePosition.\(id?.uint32Value ?? 0)"
    }

    func position(for screen: NSScreen) -> CGPoint {
        let key = key(for: screen)
        if let value = UserDefaults.standard.string(forKey: key) {
            let parts = value.split(separator: ",").compactMap { Double($0) }
            if parts.count == 2 { return CGPoint(x: parts[0], y: parts[1]) }
        }
        let visible = screen.visibleFrame
        return CGPoint(x: visible.maxX - 180, y: visible.minY + 150)
    }

    func save(_ point: CGPoint, for screen: NSScreen) {
        UserDefaults.standard.set("\(point.x),\(point.y)", forKey: key(for: screen))
    }

    func constrained(_ point: CGPoint, to screen: NSScreen, margin: CGFloat = 90) -> CGPoint {
        let frame = screen.visibleFrame.insetBy(dx: margin, dy: margin)
        guard !frame.isEmpty else { return CGPoint(x: screen.frame.midX, y: screen.frame.midY) }
        return CGPoint(
            x: min(max(point.x, frame.minX), frame.maxX),
            y: min(max(point.y, frame.minY), frame.maxY)
        )
    }
}
