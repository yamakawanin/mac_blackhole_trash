import AppKit
import Metal

@MainActor
enum FileIconTextureProvider {
    static let maximumDetailedItems = 12

    static func representativeColours(
        for proxies: [DragVisualProxy]
    ) -> [SIMD4<Float>] {
        proxies.prefix(maximumDetailedItems).map { proxy in
            guard let data = proxy.icon.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: data),
                  let colour = bitmap.colorAt(
                    x: bitmap.pixelsWide / 2,
                    y: bitmap.pixelsHigh / 2
                  )?.usingColorSpace(.sRGB)
            else { return SIMD4(0.65, 0.78, 1, 1) }
            return SIMD4(
                Float(colour.redComponent),
                Float(colour.greenComponent),
                Float(colour.blueComponent),
                Float(colour.alphaComponent)
            )
        }
    }
}
