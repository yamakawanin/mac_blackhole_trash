import CoreVideo
import Metal

final class CaptureTextureBridge: @unchecked Sendable {
    private let lock = NSLock()
    private var textureCache: CVMetalTextureCache?
    private var retainedCVTexture: CVMetalTexture?
    private var retainedTexture: MTLTexture?

    init(device: MTLDevice) {
        CVMetalTextureCacheCreate(
            kCFAllocatorDefault,
            nil,
            device,
            nil,
            &textureCache
        )
    }

    func update(pixelBuffer: CVPixelBuffer) {
        guard let textureCache else { return }
        var cvTexture: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault,
            textureCache,
            pixelBuffer,
            nil,
            // The matching sRGB texture/drawable transfer functions cancel
            // for captured code values. Their primaries are identified by the
            // display profile attached to the CAMetalLayer.
            .bgra8Unorm_srgb,
            CVPixelBufferGetWidth(pixelBuffer),
            CVPixelBufferGetHeight(pixelBuffer),
            0,
            &cvTexture
        )
        guard status == kCVReturnSuccess,
              let cvTexture,
              let texture = CVMetalTextureGetTexture(cvTexture)
        else { return }
        lock.lock()
        retainedCVTexture = cvTexture
        retainedTexture = texture
        lock.unlock()
    }

    func latestTexture() -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }
        return retainedTexture
    }

    func clear() {
        lock.lock()
        retainedTexture = nil
        retainedCVTexture = nil
        lock.unlock()
        if let textureCache { CVMetalTextureCacheFlush(textureCache, 0) }
    }
}
