import AppKit
import CoreMedia
import CoreVideo
import Metal
import ScreenCaptureKit

enum DesktopCaptureState: Equatable {
    case disabled
    case requestingPermission
    case active
    case restartRequired
    case denied
    case failed(String)

    func description(language: AppLanguage) -> String {
        switch (self, language) {
        case (.disabled, .english):
            "Live Desktop is disabled"
        case (.disabled, .simplifiedChinese):
            "实时桌面已停用"
        case (.requestingPermission, .english):
            "Requesting Screen Recording permission…"
        case (.requestingPermission, .simplifiedChinese):
            "正在请求屏幕录制权限…"
        case (.active, .english):
            "Active — real desktop pixels are locally lensed"
        case (.active, .simplifiedChinese):
            "已启用 — 正在本机扭曲真实桌面像素"
        case (.restartRequired, .english):
            "Permission changed — quit and reopen this app, then recheck"
        case (.restartRequired, .simplifiedChinese):
            "权限已更改 — 请退出并重新打开本程序，然后重新检测"
        case (.denied, .english):
            "Permission denied — grant Screen Recording to show the desktop"
        case (.denied, .simplifiedChinese):
            "权限被拒绝 — 请授予屏幕录制权限以显示桌面"
        case (.failed(let message), .english):
            "Capture failed: \(message)"
        case (.failed(let message), .simplifiedChinese):
            "捕获失败：\(message)"
        }
    }
}

final class ScreenCaptureManager: NSObject, SCStreamOutput, SCStreamDelegate,
                                  @unchecked Sendable {
    let textureBridge: CaptureTextureBridge
    var onStateChange: (@Sendable (DesktopCaptureState) -> Void)?

    private let outputQueue = DispatchQueue(
        label: "dev.s13k.BlackHoleTrash.screen-capture",
        qos: .userInteractive
    )
    private let stateLock = NSLock()
    private var stream: SCStream?
    private var deliveredFirstFrame = false

    init(device: MTLDevice) {
        textureBridge = CaptureTextureBridge(device: device)
        super.init()
    }

    func start(displayID: CGDirectDisplayID, backingScale: CGFloat) async throws {
        await stop()

        let content = try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<SCShareableContent, Error>) in
            SCShareableContent.getExcludingDesktopWindows(
                false,
                onScreenWindowsOnly: false
            ) { content, error in
                if let content { continuation.resume(returning: content) }
                else {
                    continuation.resume(
                        throwing: error ?? CocoaError(.featureUnsupported)
                    )
                }
            }
        }
        guard let display = content.displays.first(where: { $0.displayID == displayID })
        else { throw CocoaError(.fileNoSuchFile) }

        let ownApplications = content.applications.filter {
            $0.processID == ProcessInfo.processInfo.processIdentifier
        }
        let filter = SCContentFilter(
            display: display,
            excludingApplications: ownApplications,
            exceptingWindows: []
        )
        if #available(macOS 14.2, *) {
            filter.includeMenuBar = true
        }

        let configuration = SCStreamConfiguration()
        let nativeWidth = max(1, Int(CGDisplayPixelsWide(displayID)))
        let nativeHeight = max(1, Int(CGDisplayPixelsHigh(displayID)))
        let maximumWidth = 2560
        let scale = min(1.0, Double(maximumWidth) / Double(nativeWidth))
        configuration.width = Int(Double(nativeWidth) * scale)
        configuration.height = Int(Double(nativeHeight) * scale)
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.queueDepth = 3
        configuration.showsCursor = false
        configuration.capturesAudio = false
        configuration.scalesToFit = true
        configuration.preservesAspectRatio = true
        configuration.shouldBeOpaque = true
        configuration.captureResolution = .best
        // Leave colorSpaceName unspecified. ScreenCaptureKit then preserves
        // the source display's color space instead of converting a Color LCD
        // or Display P3 desktop to sRGB before it reaches the overlay.
        _ = backingScale

        let newStream = SCStream(
            filter: filter,
            configuration: configuration,
            delegate: self
        )
        try newStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: outputQueue)
        try await newStream.startCapture()
        stateLock.withLock {
            stream = newStream
            deliveredFirstFrame = false
        }
    }

    func stop() async {
        let current = stateLock.withLock {
            let value = stream
            stream = nil
            deliveredFirstFrame = false
            return value
        }
        if let current { try? await current.stopCapture() }
        textureBridge.clear()
    }

    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of outputType: SCStreamOutputType
    ) {
        guard outputType == .screen,
              sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(
                sampleBuffer,
                createIfNecessary: false
              ) as? [[SCStreamFrameInfo: Any]],
              let statusNumber = attachments.first?[.status] as? NSNumber,
              SCFrameStatus(rawValue: statusNumber.intValue) == .complete,
              let pixelBuffer = sampleBuffer.imageBuffer
        else { return }
        textureBridge.update(pixelBuffer: pixelBuffer)
        let isFirst = stateLock.withLock {
            if deliveredFirstFrame { return false }
            deliveredFirstFrame = true
            return true
        }
        if isFirst { onStateChange?(.active) }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        textureBridge.clear()
        onStateChange?(.failed(error.localizedDescription))
    }
}
