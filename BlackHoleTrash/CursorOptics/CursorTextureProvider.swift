import AppKit
import Metal

@MainActor
enum CursorTextureProvider {
    struct Result {
        let texture: MTLTexture
        let sizePixels: SIMD2<Float>
        let hotspotPixels: SIMD2<Float>
    }

    static func makeArrow(device: MTLDevice, side: Int = 64) -> Result? {
        let cursor = NSCursor.arrow
        guard let cgImage = cursor.image.cgImage(
            forProposedRect: nil,
            context: nil,
            hints: nil
        ) else { return nil }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb,
            width: side,
            height: side,
            mipmapped: false
        )
        descriptor.usage = [.shaderRead]
        descriptor.storageMode = .managed
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            return nil
        }

        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let colourSpace = CGColorSpaceCreateDeviceRGB()
        pixels.withUnsafeMutableBytes { bytes in
            guard let base = bytes.baseAddress,
                  let context = CGContext(
                    data: base,
                    width: side,
                    height: side,
                    bitsPerComponent: 8,
                    bytesPerRow: side * 4,
                    space: colourSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return }
            context.clear(CGRect(x: 0, y: 0, width: side, height: side))
            context.interpolationQuality = .high
            let imageSize = cursor.image.size
            let scale = min(
                CGFloat(side) / max(imageSize.width, 1),
                CGFloat(side) / max(imageSize.height, 1)
            )
            context.draw(
                cgImage,
                in: CGRect(
                    x: 0,
                    y: CGFloat(side) - imageSize.height * scale,
                    width: imageSize.width * scale,
                    height: imageSize.height * scale
                )
            )
        }
        pixels.withUnsafeBytes {
            texture.replace(
                region: MTLRegionMake2D(0, 0, side, side),
                mipmapLevel: 0,
                withBytes: $0.baseAddress!,
                bytesPerRow: side * 4
            )
        }
        texture.label = "OS arrow optical source"
        return Result(
            texture: texture,
            sizePixels: SIMD2(28, 28),
            hotspotPixels: SIMD2(
                Float(cursor.hotSpot.x / max(cursor.image.size.width, 1)) * 28,
                Float(cursor.hotSpot.y / max(cursor.image.size.height, 1)) * 28
            )
        )
    }
}
