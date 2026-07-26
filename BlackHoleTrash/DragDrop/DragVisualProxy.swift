import AppKit
import Foundation

@MainActor
struct DragVisualProxy {
    let sourceURL: URL
    let displayName: String
    let icon: NSImage
    let fileSize: Int64
    let isDirectory: Bool

    init?(url: URL) {
        guard let values = try? url.resourceValues(forKeys: [
            .localizedNameKey, .fileSizeKey, .isDirectoryKey
        ]) else { return nil }
        sourceURL = url
        displayName = values.localizedName ?? url.lastPathComponent
        icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 64, height: 64)
        fileSize = Int64(values.fileSize ?? 0)
        isDirectory = values.isDirectory == true
    }

    init(simulatedName: String, icon: NSImage, isDirectory: Bool = false) {
        sourceURL = URL(fileURLWithPath: "/dev/null/\(simulatedName)")
        displayName = simulatedName
        self.icon = icon
        self.icon.size = NSSize(width: 64, height: 64)
        fileSize = 0
        self.isDirectory = isDirectory
    }
}
