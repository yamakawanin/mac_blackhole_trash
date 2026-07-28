import AppKit

@MainActor
final class DiagnosticsOverlayView: NSVisualEffectView {
    private let label = NSTextField(labelWithString: "")
    private var motionSummary = "motion unavailable"

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        material = .hudWindow
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 8
        label.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        label.textColor = .white
        label.maximumNumberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.frame = bounds.insetBy(dx: 10, dy: 8)
        label.autoresizingMask = [.width, .height]
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(
        _ value: RendererDiagnostics,
        trash: TrashStatistics,
        activeBounds: CGRect
    ) {
        let gpu = value.gpuMilliseconds > 0
            ? String(format: "%.2f ms", value.gpuMilliseconds) : "N/A"
        label.stringValue = """
        FPS \(String(format: "%.1f", value.fps))  CPU \(String(format: "%.2f", value.cpuMilliseconds)) ms
        GPU \(gpu)
        active \(Int(activeBounds.width))×\(Int(activeBounds.height))
        render \(Int(value.activeResolution.width))×\(Int(value.activeResolution.height))
        geodesics \(value.geodesicSteps)  bloom \(Int(value.bloomResolution.width))×\(Int(value.bloomResolution.height))
        particles \(value.particleCount)  proxies \(value.proxyCount)  cursor \(value.cursorInstances)
        Trash \(trash.formattedSize)  mass \(String(format: "%.3f", value.normalizedMass))
        quality \(value.quality)
        \(motionSummary)
        """
    }

    func updateMotion(
        _ value: BlackHoleMotionSnapshot,
        safeRegion: CGRect,
        visualCenter: CGPoint,
        dropTargetCenter: CGPoint
    ) {
        let anchor = value.absorptionAnchor.map {
            String(format: "%.0f,%.0f", $0.x, $0.y)
        } ?? "none"
        motionSummary = """
        motion \(value.state.rawValue)  logical \(Int(value.logicalCenter.x)),\(Int(value.logicalCenter.y))
        visual \(Int(visualCenter.x)),\(Int(visualCenter.y))  target \(Int(dropTargetCenter.x)),\(Int(dropTargetCenter.y))
        velocity \(String(format: "%.1f,%.1f", value.velocity.dx, value.velocity.dy))  desired \(String(format: "%.1f,%.1f", value.desiredVelocity.dx, value.desiredVelocity.dy))
        boundary \(String(format: "%.1f,%.1f", value.boundaryForce.dx, value.boundaryForce.dy))  slowdown \(String(format: "%.2f", value.interactionMultiplier))
        safe \(Int(safeRegion.minX)),\(Int(safeRegion.minY))–\(Int(safeRegion.maxX)),\(Int(safeRegion.maxY))  anchor \(anchor)
        """
    }
}
