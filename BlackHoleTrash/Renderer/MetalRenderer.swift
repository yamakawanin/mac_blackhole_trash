import MetalKit
import QuartzCore
import ImageIO
import UniformTypeIdentifiers

struct RendererDiagnostics: Sendable {
    var fps: Double = 0
    var cpuMilliseconds: Double = 0
    var gpuMilliseconds: Double = 0
    var activeResolution = CGSize.zero
    var bloomResolution = CGSize.zero
    var geodesicSteps: UInt32 = 0
    var particleCount: UInt32 = 0
    var proxyCount = 0
    var cursorInstances = 0
    var normalizedMass: Float = 0
    var quality = ""
}

private final class GPUFrameTimingStore: @unchecked Sendable {
    private let lock = NSLock()
    private var milliseconds: Double = 0

    func record(_ commandBuffer: MTLCommandBuffer) {
        let duration = commandBuffer.gpuEndTime - commandBuffer.gpuStartTime
        guard duration.isFinite, duration > 0 else { return }
        lock.withLock { milliseconds = duration * 1000 }
    }

    func latest() -> Double {
        lock.withLock { milliseconds }
    }
}

private final class DiagnosticReadback: @unchecked Sendable {
    let buffer: MTLBuffer

    init(_ buffer: MTLBuffer) {
        self.buffer = buffer
    }
}

@MainActor
final class MetalRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let scenePipeline: MTLRenderPipelineState
    private let blackHolePipeline: MTLRenderPipelineState
    private let bloomExtractPipeline: MTLRenderPipelineState
    private let bloomBlurPipeline: MTLRenderPipelineState
    private let temporalPipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    private let particleUpdatePipeline: MTLComputePipelineState
    private let particleRenderPipeline: MTLRenderPipelineState
    private let fileMeshPipeline: MTLRenderPipelineState
    private let fileFragmentPipeline: MTLRenderPipelineState
    private let fileTrailPipeline: MTLRenderPipelineState
    private let fileDustPipeline: MTLRenderPipelineState
    private let fileParticleUpdatePipeline: MTLComputePipelineState
    private let absorptionParticleBuffer: MTLBuffer

    private var sceneTexture: MTLTexture?
    private var hdrTexture: MTLTexture?
    private var bloomTextureA: MTLTexture?
    private var bloomTextureB: MTLTexture?
    private var resolvedTexture: MTLTexture?
    private var historyTexture: MTLTexture?
    private var particleBuffer: MTLBuffer?
    private var allocatedParticleCapacity = 0
    private var lastDrawableSize = CGSize.zero
    private var startTime = ProcessInfo.processInfo.systemUptime
    private var previousTime = ProcessInfo.processInfo.systemUptime
    private var diagnosticsEpoch = ProcessInfo.processInfo.systemUptime
    private var diagnosticsFrames = 0
    private var frameIndex: UInt32 = 0
    private var historyValid = false
    private var lastSettings = RenderSettings()
    private let gpuTiming = GPUFrameTimingStore()
    private var pressureFrames = 0
    private var adaptivePressure = 0
    private var displayedMass: Float = 0
    private var diagnosticFramePath =
        ProcessInfo.processInfo.environment["BLACKHOLE_CAPTURE_FRAME"]
    private var diagnosticFrameDelay = ProcessInfo.processInfo.environment[
        "BLACKHOLE_CAPTURE_DELAY"
    ].flatMap(Int.init) ?? 20
    private let diagnosticCursorEnabled =
        ProcessInfo.processInfo.environment[
            "BLACKHOLE_DIAGNOSTIC_CURSOR"
        ] == "1"
    private let diagnosticMass = ProcessInfo.processInfo.environment[
        "BLACKHOLE_DIAGNOSTIC_MASS"
    ].flatMap(Float.init)
    private let diagnosticBackgroundEnabled =
        ProcessInfo.processInfo.environment[
            "BLACKHOLE_DIAGNOSTIC_BACKGROUND"
        ] == "1"

    var normalizedMass: Float = 0
    var settings = RenderSettings() {
        didSet {
            if settings != oldValue { resetTemporalHistory() }
        }
    }
    var interaction = PointerSample()
    var consumption: ConsumptionEvent?
    var fileAbsorption: FileAbsorptionEvent?
    var ejection: EjectionEvent?
    var collapseStart: TimeInterval?
    var burstStart: TimeInterval?
    var reduceMotion = false
    var captureTextureProvider: (() -> MTLTexture?)?
    var captureUVRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    private var selectedImageTexture: MTLTexture?
    private var proxyIconTexture: MTLTexture?
    private var cursorTexture: MTLTexture?
    private var cursorTextureSize = SIMD2<Float>(28, 28)
    private var cursorHotspot = SIMD2<Float>(2, 2)
    private let cursorHistory = CursorHistoryManager()
    var cursorPositionProvider: (() -> CGPoint?)?
    var onDiagnostics: ((RendererDiagnostics) -> Void)?
    private(set) var temporalHistoryGeneration: UInt64 = 0

    init?(view: MTKView, outputColorSpace: CGColorSpace? = nil) {
        let destinationColorSpace =
            outputColorSpace ??
            CGColorSpace(name: CGColorSpace.sRGB)!
        guard let device = view.device ?? MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "fullScreenVertex"),
              let sceneFragment = library.makeFunction(name: "sceneAssemblyFragment"),
              let blackHoleFragment = library.makeFunction(name: "blackHoleFragment"),
              let bloomExtract = library.makeFunction(name: "bloomExtractFragment"),
              let bloomBlur = library.makeFunction(name: "bloomBlurFragment"),
              let temporal = library.makeFunction(name: "temporalAAFragment"),
              let composite = library.makeFunction(name: "transparentCompositeFragment"),
              let particleUpdate = library.makeFunction(name: "particleUpdateKernel"),
              let particleVertex = library.makeFunction(name: "particleVertex"),
              let particleFragment = library.makeFunction(name: "particleFragment"),
              let fileMeshVertex = library.makeFunction(name: "fileMeshVertex"),
              let fileFragmentVertex = library.makeFunction(name: "fileFragmentVertex"),
              let fileFragmentFragment = library.makeFunction(name: "fileFragmentFragment"),
              let fileTrailVertex = library.makeFunction(name: "fileTrailVertex"),
              let fileTrailFragment = library.makeFunction(name: "fileTrailFragment"),
              let fileDustVertex = library.makeFunction(name: "fileDustVertex"),
              let fileDustFragment = library.makeFunction(name: "fileDustFragment"),
              let fileParticleUpdate = library.makeFunction(
                name: "fileAbsorptionUpdateKernel"
              )
        else { return nil }
        self.device = device
        commandQueue = queue

        func makeRenderPipeline(
            fragment: MTLFunction,
            format: MTLPixelFormat,
            blending: Bool = false
        ) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            descriptor.colorAttachments[0].pixelFormat = format
            if blending {
                descriptor.colorAttachments[0].isBlendingEnabled = true
                descriptor.colorAttachments[0].sourceRGBBlendFactor = .one
                descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
                descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }

        guard let scenePipeline = makeRenderPipeline(
                  fragment: sceneFragment, format: .rgba16Float
              ),
              let blackHolePipeline = makeRenderPipeline(
                  fragment: blackHoleFragment, format: .rgba16Float
              ),
              let bloomExtractPipeline = makeRenderPipeline(
                  fragment: bloomExtract, format: .rgba16Float
              ),
              let bloomBlurPipeline = makeRenderPipeline(
                  fragment: bloomBlur, format: .rgba16Float
              ),
              let temporalPipeline = makeRenderPipeline(
                  fragment: temporal, format: .rgba16Float
              ),
              let compositePipeline = makeRenderPipeline(
                  fragment: composite,
                  format: .bgra8Unorm_srgb,
                  blending: true
              )
        else { return nil }
        self.scenePipeline = scenePipeline
        self.blackHolePipeline = blackHolePipeline
        self.bloomExtractPipeline = bloomExtractPipeline
        self.bloomBlurPipeline = bloomBlurPipeline
        self.temporalPipeline = temporalPipeline
        self.compositePipeline = compositePipeline

        guard let computePipeline = try? device.makeComputePipelineState(
            function: particleUpdate
        ) else { return nil }
        particleUpdatePipeline = computePipeline

        let particleDescriptor = MTLRenderPipelineDescriptor()
        particleDescriptor.vertexFunction = particleVertex
        particleDescriptor.fragmentFunction = particleFragment
        particleDescriptor.colorAttachments[0].pixelFormat = .rgba16Float
        particleDescriptor.colorAttachments[0].isBlendingEnabled = true
        particleDescriptor.colorAttachments[0].rgbBlendOperation = .add
        particleDescriptor.colorAttachments[0].alphaBlendOperation = .add
        particleDescriptor.colorAttachments[0].sourceRGBBlendFactor = .one
        particleDescriptor.colorAttachments[0].destinationRGBBlendFactor = .one
        particleDescriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        particleDescriptor.colorAttachments[0].destinationAlphaBlendFactor = .one
        guard let particlePipeline = try? device.makeRenderPipelineState(
            descriptor: particleDescriptor
        ) else { return nil }
        particleRenderPipeline = particlePipeline
        guard let fileUpdatePipeline = try? device.makeComputePipelineState(
                  function: fileParticleUpdate
              ),
              let absorptionBuffer = device.makeBuffer(
                  length: 2_048 * 64,
                  options: .storageModeShared
              )
        else { return nil }
        fileParticleUpdatePipeline = fileUpdatePipeline
        absorptionParticleBuffer = absorptionBuffer
        absorptionParticleBuffer.label = "GPU absorption matter particles"
        memset(
            absorptionParticleBuffer.contents(),
            0,
            absorptionParticleBuffer.length
        )

        func makeMatterPipeline(
            vertexFunction: MTLFunction,
            fragmentFunction: MTLFunction,
            additive: Bool
        ) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = .rgba16Float
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .one
            descriptor.colorAttachments[0].destinationRGBBlendFactor =
                additive ? .one : .oneMinusSourceAlpha
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
            descriptor.colorAttachments[0].destinationAlphaBlendFactor =
                additive ? .one : .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        guard let fileMesh = makeMatterPipeline(
                  vertexFunction: fileMeshVertex,
                  fragmentFunction: fileFragmentFragment,
                  additive: false
              ),
              let fileFragments = makeMatterPipeline(
                  vertexFunction: fileFragmentVertex,
                  fragmentFunction: fileFragmentFragment,
                  additive: false
              ),
              let fileTrails = makeMatterPipeline(
                  vertexFunction: fileTrailVertex,
                  fragmentFunction: fileTrailFragment,
                  additive: false
              ),
              let fileDust = makeMatterPipeline(
                  vertexFunction: fileDustVertex,
                  fragmentFunction: fileDustFragment,
                  additive: true
              )
        else { return nil }
        fileMeshPipeline = fileMesh
        fileFragmentPipeline = fileFragments
        fileTrailPipeline = fileTrails
        fileDustPipeline = fileDust

        super.init()
        if let cursor = CursorTextureProvider.makeArrow(device: device) {
            cursorTexture = cursor.texture
            cursorTextureSize = cursor.sizePixels
            cursorHotspot = cursor.hotspotPixels
        }
        view.device = device
        view.delegate = self
        // Matching transfer functions preserve capture code values while the
        // layer's native display profile supplies the correct primaries.
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.framebufferOnly = false
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        if let metalLayer = view.layer as? CAMetalLayer {
            metalLayer.isOpaque = false
            // Core Animation color-matches the drawable using the same native
            // profile as the ScreenCaptureKit source display.
            metalLayer.colorspace = destinationColorSpace
        }
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.preferredFramesPerSecond = 30
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        allocateTextures(size: size)
        resetTemporalHistory()
    }

    func resetTemporalHistory() {
        temporalHistoryGeneration &+= 1
        historyValid = false
    }

    func draw(in view: MTKView) {
        let cpuStart = ProcessInfo.processInfo.systemUptime
        guard view.drawableSize.width > 1, view.drawableSize.height > 1,
              let drawable = view.currentDrawable,
              let finalPass = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer()
        else { return }
        updateAdaptivePressure(view: view)
        if sceneTexture == nil || lastDrawableSize != view.drawableSize {
            allocateTextures(size: view.drawableSize)
        }
        guard let sceneTexture,
              let hdrTexture,
              let bloomTextureA,
              let bloomTextureB,
              let resolvedTexture,
              let historyTexture
        else { return }
        ensureParticleBuffer()

        let now = ProcessInfo.processInfo.systemUptime
        let collapse = collapseProgress(now: now)
        let burst = burstProgress(now: now)
        let absorptionPulse: Float = {
            guard let progress = consumption?.progress else { return 0 }
            let responseTime = max((progress - 0.88) / 0.12, 0)
            let damped = exp(-3.2 * responseTime) *
                sin(responseTime * .pi * 3)
            return max(damped, 0) *
                settings.absorptionResponseStrength * 0.18
        }()
        let delta = Float(min(max(now - previousTime, 0), 0.1))
        let targetMass = diagnosticMass.map { min(max($0, 0), 1) } ??
            normalizedMass
        displayedMass += (targetMass - displayedMass) * min(delta * 2.8, 1)
        let particleCount = effectiveParticleCount()
        // The window controller moves the logical center and hit target
        // together. Inside each local renderer the logical center is exact;
        // optical "life" is applied to mass/ring parameters, never by
        // separating the visible hole from its clickable center.
        let centre = SIMD2<Float>(0.5, 0.5)
        var frame = FrameUniforms(
            resolution: SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height)),
            time: Float(now - startTime),
            deltaTime: Float(min(now - previousTime, 0.1)),
            frameIndex: frameIndex,
            normalizedTrashMass: displayedMass,
            consumptionProgress: consumption?.progress ?? -1,
            collapseProgress: collapse,
            reduceMotion: reduceMotion ? 1 : 0,
            historyValid: historyValid ? 1 : 0,
            particleBurst: reduceMotion
                ? 0
                : max(particleBurst(burst: burst), absorptionPulse),
            padding: particleCount,
            proxyCount: UInt32(
                consumption?.detailedItemCount ?? ejection?.detailedItemCount ?? 0
            ),
            totalDropCount: UInt32(
                consumption?.totalItemCount ?? ejection?.itemCount ?? 0
            ),
            blackHoleCenter: centre,
            interactionInfluence: Float(interaction.influence),
            ejectionProgress: ejection?.progress ?? -1
        )
        previousTime = now
        frameIndex &+= 1
        // AppKit interaction coordinates are points in MTKView bounds, not
        // backing pixels. Normalize against bounds so Retina scale does not
        // shift the foreground source by a factor of two.
        var pointer = makeInteractionUniforms(viewSize: view.bounds.size)
        var shaderSettings = ShaderRenderSettings(settings)
        if settings.localPerturbationEnabled && displayedMass > 0 {
            let t = Float(now - startTime)
            let perturbation =
                sin(t * 0.47 + 0.3) * 0.0045 +
                sin(t * 0.83 + 1.7) * 0.0025
            shaderSettings.holeRadius *= 1 + perturbation
            shaderSettings.bloomIntensity *= 1 +
                sin(t * 0.61 + 2.1) * 0.045
        }
        shaderSettings.holeRadius *= 1 + absorptionPulse * 0.025
        shaderSettings.bloomIntensity *= 1 + absorptionPulse * 0.16
        shaderSettings.holeRadius *= Float(
            600 / max(view.bounds.height, 1)
        )
        if adaptivePressure >= 1 {
            shaderSettings.bloomRadius *= 0.65
        }
        if adaptivePressure >= 4 {
            shaderSettings.geodesicSteps = max(
                16,
                shaderSettings.geodesicSteps - UInt32((adaptivePressure - 3) * 8)
            )
        }
        let capturedTexture = captureTextureProvider?()
        var capture = CaptureUniforms(
            uvOrigin: SIMD2(Float(captureUVRect.minX), Float(captureUVRect.minY)),
            uvSize: SIMD2(Float(captureUVRect.width), Float(captureUVRect.height)),
            isActive: capturedTexture == nil ? 0 : 1,
            imageActive: selectedImageTexture == nil ? 0 : 1,
            proxyIconsActive: proxyIconTexture == nil ? 0 : 1,
            proceduralActive: diagnosticBackgroundEnabled ? 1 : 0
        )
        let cursorPosition = diagnosticCursorEnabled
            ? CGPoint(
                x: 0.505,
                y: 0.5
            )
            : cursorPositionProvider?()
        cursorHistory.record(position: cursorPosition, at: now)
        var cursorSamples = cursorHistory.delayTable(now: now)
        let delayStrength = settings.cursorDelayEnabled
            ? max(settings.cursorDelayStrength, 0.01) : 0
        var cursorOptics = CursorOpticsUniforms(
            textureSizePixels: cursorTextureSize,
            hotspotPixels: cursorHotspot,
            directCursorPosition: cursorPosition.map {
                SIMD2(Float($0.x), Float($0.y))
            } ?? SIMD2(-10, -10),
            directSuppressionRadiusPixels: 18,
            // The shader maps geometric travel time into this fixed history
            // table. A smaller denominator selects an older sample.
            maximumDelay: delayStrength > 0 ? 1.6 / delayStrength : 160,
            intensity: diagnosticCursorEnabled
                ? 1 : settings.cursorAfterimageIntensity,
            sampleCount: UInt32(cursorSamples.count),
            enabled: settings.cursorAfterimageEnabled || diagnosticCursorEnabled
                ? 1 : 0,
            debugMode: settings.debugMode.shaderValue,
            padding: 0
        )
        var dragOptics = makeDragOpticsUniforms(viewSize: view.bounds.size)

        encodeScene(
            commandBuffer,
            target: sceneTexture,
            frame: &frame,
            pointer: &pointer,
            settings: &shaderSettings,
            capture: &capture,
            capturedTexture: capturedTexture
        )
        encodeBlackHole(
            commandBuffer,
            target: hdrTexture,
            scene: sceneTexture,
            frame: &frame,
            settings: &shaderSettings,
            cursorSamples: &cursorSamples,
            cursorOptics: &cursorOptics,
            dragOptics: &dragOptics
        )
        encodeFileAbsorption(
            commandBuffer,
            target: hdrTexture,
            frame: &frame,
            now: now
        )
        encodeParticles(
            commandBuffer,
            target: hdrTexture,
            frame: &frame,
            settings: &shaderSettings,
            count: Int(particleCount)
        )
        encodeBloom(
            commandBuffer,
            hdr: hdrTexture,
            first: bloomTextureA,
            second: bloomTextureB,
            settings: &shaderSettings,
            frame: &frame
        )
        encodeTemporalAA(
            commandBuffer,
            current: hdrTexture,
            bloom: bloomTextureA,
            history: historyTexture,
            target: resolvedTexture,
            frame: &frame,
            settings: &shaderSettings
        )
        if let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.copy(
                from: resolvedTexture,
                sourceSlice: 0,
                sourceLevel: 0,
                sourceOrigin: .init(x: 0, y: 0, z: 0),
                sourceSize: .init(
                    width: resolvedTexture.width,
                    height: resolvedTexture.height,
                    depth: 1
                ),
                to: historyTexture,
                destinationSlice: 0,
                destinationLevel: 0,
                destinationOrigin: .init(x: 0, y: 0, z: 0)
            )
            blit.endEncoding()
        }
        historyValid = true
        encodeComposite(
            commandBuffer,
            pass: finalPass,
            source: resolvedTexture,
            frame: &frame,
            settings: &shaderSettings
        )
        encodeDiagnosticFrameCapture(
            commandBuffer,
            drawable: drawable,
            width: Int(view.drawableSize.width),
            height: Int(view.drawableSize.height)
        )

        commandBuffer.present(drawable)
        let timingStore = gpuTiming
        commandBuffer.addCompletedHandler { completed in
            timingStore.record(completed)
        }
        commandBuffer.commit()
        publishDiagnostics(
            cpuStart: cpuStart,
            now: now,
            bloomSize: CGSize(width: bloomTextureA.width, height: bloomTextureA.height),
            particleCount: particleCount
        )
        lastSettings = settings
    }

    private func encodeScene(
        _ buffer: MTLCommandBuffer,
        target: MTLTexture,
        frame: inout FrameUniforms,
        pointer: inout InteractionUniforms,
        settings: inout ShaderRenderSettings,
        capture: inout CaptureUniforms,
        capturedTexture: MTLTexture?
    ) {
        let pass = renderPass(target: target, clear: true)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Unified local scene assembly"
        encoder.setRenderPipelineState(scenePipeline)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&pointer, length: MemoryLayout<InteractionUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&settings, length: MemoryLayout<ShaderRenderSettings>.stride, index: 2)
        encoder.setFragmentBytes(&capture, length: MemoryLayout<CaptureUniforms>.stride, index: 3)
        if let capturedTexture { encoder.setFragmentTexture(capturedTexture, index: 0) }
        if let selectedImageTexture {
            encoder.setFragmentTexture(selectedImageTexture, index: 1)
        }
        if let proxyIconTexture {
            encoder.setFragmentTexture(proxyIconTexture, index: 2)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeBlackHole(
        _ buffer: MTLCommandBuffer,
        target: MTLTexture,
        scene: MTLTexture,
        frame: inout FrameUniforms,
        settings: inout ShaderRenderSettings,
        cursorSamples: inout [CursorDelaySample],
        cursorOptics: inout CursorOpticsUniforms,
        dragOptics: inout DragOpticsUniforms
    ) {
        guard let encoder = buffer.makeRenderCommandEncoder(
            descriptor: renderPass(target: target, clear: true)
        ) else { return }
        encoder.label = "Ported black-hole geodesic pass"
        encoder.setRenderPipelineState(blackHolePipeline)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&settings, length: MemoryLayout<ShaderRenderSettings>.stride, index: 1)
        cursorSamples.withUnsafeBytes {
            if let base = $0.baseAddress {
                encoder.setFragmentBytes(base, length: $0.count, index: 2)
            }
        }
        encoder.setFragmentBytes(
            &cursorOptics,
            length: MemoryLayout<CursorOpticsUniforms>.stride,
            index: 3
        )
        encoder.setFragmentBytes(
            &dragOptics,
            length: MemoryLayout<DragOpticsUniforms>.stride,
            index: 4
        )
        encoder.setFragmentTexture(scene, index: 0)
        if let cursorTexture {
            encoder.setFragmentTexture(cursorTexture, index: 1)
        }
        if let proxyIconTexture {
            encoder.setFragmentTexture(proxyIconTexture, index: 2)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeParticles(
        _ buffer: MTLCommandBuffer,
        target: MTLTexture,
        frame: inout FrameUniforms,
        settings: inout ShaderRenderSettings,
        count: Int
    ) {
        guard count > 0, let particleBuffer else { return }
        if let compute = buffer.makeComputeCommandEncoder() {
            compute.label = "GPU particle update"
            compute.setComputePipelineState(particleUpdatePipeline)
            compute.setBuffer(particleBuffer, offset: 0, index: 0)
            compute.setBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
            let width = min(particleUpdatePipeline.maxTotalThreadsPerThreadgroup, 128)
            compute.dispatchThreads(
                MTLSize(width: count, height: 1, depth: 1),
                threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1)
            )
            compute.endEncoding()
        }
        guard let render = buffer.makeRenderCommandEncoder(
            descriptor: renderPass(target: target, clear: false)
        ) else { return }
        render.label = "Post-lensing Hawking particles"
        render.setRenderPipelineState(particleRenderPipeline)
        render.setVertexBuffer(particleBuffer, offset: 0, index: 0)
        render.setVertexBytes(
            &frame,
            length: MemoryLayout<FrameUniforms>.stride,
            index: 1
        )
        render.setVertexBytes(
            &settings,
            length: MemoryLayout<ShaderRenderSettings>.stride,
            index: 2
        )
        render.drawPrimitives(
            type: .point,
            vertexStart: 0,
            vertexCount: count * 2
        )
        render.endEncoding()
    }

    private func encodeFileAbsorption(
        _ buffer: MTLCommandBuffer,
        target: MTLTexture,
        frame: inout FrameUniforms,
        now: TimeInterval
    ) {
        guard let event = fileAbsorption,
              let proxyIconTexture,
              event.progress(at: now) < 1
        else { return }
        let itemCount = UInt32(min(max(event.itemCount, 1), 12))
        let fragments: UInt32
        let baseDust: UInt32
        switch settings.absorptionQualityPreset {
        case .low:
            fragments = 12; baseDust = 300
        case .medium:
            fragments = 18; baseDust = 600
        case .high, .originalGhosttyMatch:
            fragments = 24; baseDust = 1_000
        case .ultra:
            fragments = 32; baseDust = 1_500
        }
        let dust = UInt32(
            min(
                max(
                    Float(baseDust) * settings.absorptionParticleAmount,
                    0
                ),
                1_500
            )
        )
        var uniforms = FileAbsorptionUniforms(
            sourcePosition: event.sourcePosition,
            inheritedVelocity: event.inheritedVelocity,
            progress: event.progress(at: now),
            itemCount: itemCount,
            fragmentsPerItem: fragments,
            fineParticleCount: dust,
            phase: event.phase(at: now).rawValue,
            reduceMotion: reduceMotion ? 1 : 0,
            captureStrength: settings.absorptionCaptureStrength,
            tidalStrength: settings.tidalDeformationStrength,
            fragmentationAmount: settings.fragmentationAmount,
            redshiftStrength: settings.absorptionRedshiftStrength,
            timeSlowingStrength: settings.absorptionTimeSlowingStrength,
            responseStrength: settings.absorptionResponseStrength,
            horizonRadius: max(
                settings.holeRadius *
                    UnifiedLensingModel.visualMassScale(
                        normalizedMass: displayedMass,
                        collapseProgress: collapseProgress(now: now)
                    ),
                0.003
            ),
            debugMode: settings.debugMode.shaderValue,
            generation: event.generation
        )
        let largeCount = itemCount * fragments
        let simulatedCount = min(largeCount + dust, 2_048)
        if simulatedCount > 0,
           let compute = buffer.makeComputeCommandEncoder() {
            compute.label = "GPU file-matter semi-implicit integration"
            compute.setComputePipelineState(fileParticleUpdatePipeline)
            compute.setBuffer(absorptionParticleBuffer, offset: 0, index: 0)
            compute.setBytes(
                &frame,
                length: MemoryLayout<FrameUniforms>.stride,
                index: 1
            )
            compute.setBytes(
                &uniforms,
                length: MemoryLayout<FileAbsorptionUniforms>.stride,
                index: 2
            )
            let width = min(
                fileParticleUpdatePipeline.maxTotalThreadsPerThreadgroup,
                128
            )
            compute.dispatchThreads(
                MTLSize(width: Int(simulatedCount), height: 1, depth: 1),
                threadsPerThreadgroup: MTLSize(
                    width: width,
                    height: 1,
                    depth: 1
                )
            )
            compute.endEncoding()
        }
        guard let encoder = buffer.makeRenderCommandEncoder(
            descriptor: renderPass(target: target, clear: false)
        ) else { return }
        encoder.label = "Post-lensing file tidal matter"
        if uniforms.progress < 0.52 {
            encoder.setRenderPipelineState(fileMeshPipeline)
            encoder.setVertexBytes(
                &frame, length: MemoryLayout<FrameUniforms>.stride, index: 0
            )
            encoder.setVertexBytes(
                &uniforms,
                length: MemoryLayout<FileAbsorptionUniforms>.stride,
                index: 1
            )
            encoder.setFragmentTexture(proxyIconTexture, index: 0)
            encoder.drawPrimitives(
                type: .triangle,
                vertexStart: 0,
                vertexCount: Int(itemCount * 15 * 15 * 6)
            )
        }
        encoder.setRenderPipelineState(fileFragmentPipeline)
        encoder.setVertexBytes(
            &frame, length: MemoryLayout<FrameUniforms>.stride, index: 0
        )
        encoder.setVertexBytes(
            &uniforms,
            length: MemoryLayout<FileAbsorptionUniforms>.stride,
            index: 1
        )
        encoder.setVertexBuffer(
            absorptionParticleBuffer,
            offset: 0,
            index: 2
        )
        encoder.setFragmentTexture(proxyIconTexture, index: 0)
        encoder.drawPrimitives(
            type: .triangle,
            vertexStart: 0,
            vertexCount: Int(itemCount * fragments * 6)
        )
        if !reduceMotion {
            encoder.setRenderPipelineState(fileTrailPipeline)
            encoder.setVertexBytes(
                &frame, length: MemoryLayout<FrameUniforms>.stride, index: 0
            )
            encoder.setVertexBytes(
                &uniforms,
                length: MemoryLayout<FileAbsorptionUniforms>.stride,
                index: 1
            )
            encoder.setVertexBuffer(
                absorptionParticleBuffer,
                offset: 0,
                index: 2
            )
            encoder.setFragmentTexture(proxyIconTexture, index: 0)
            encoder.drawPrimitives(
                type: .triangle,
                vertexStart: 0,
                vertexCount: Int(dust * 6)
            )
            encoder.setRenderPipelineState(fileDustPipeline)
            encoder.setVertexBytes(
                &frame, length: MemoryLayout<FrameUniforms>.stride, index: 0
            )
            encoder.setVertexBytes(
                &uniforms,
                length: MemoryLayout<FileAbsorptionUniforms>.stride,
                index: 1
            )
            encoder.setVertexBuffer(
                absorptionParticleBuffer,
                offset: 0,
                index: 2
            )
            encoder.setFragmentTexture(proxyIconTexture, index: 0)
            encoder.drawPrimitives(
                type: .point,
                vertexStart: 0,
                vertexCount: Int(dust)
            )
        }
        encoder.endEncoding()
    }

    private func encodeBloom(
        _ buffer: MTLCommandBuffer,
        hdr: MTLTexture,
        first: MTLTexture,
        second: MTLTexture,
        settings: inout ShaderRenderSettings,
        frame: inout FrameUniforms
    ) {
        if let extract = buffer.makeRenderCommandEncoder(
            descriptor: renderPass(target: first, clear: true)
        ) {
            extract.label = "Bloom bright extraction"
            extract.setRenderPipelineState(bloomExtractPipeline)
            extract.setFragmentBytes(&settings, length: MemoryLayout<ShaderRenderSettings>.stride, index: 0)
            extract.setFragmentBytes(
                &frame,
                length: MemoryLayout<FrameUniforms>.stride,
                index: 1
            )
            extract.setFragmentTexture(hdr, index: 0)
            extract.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            extract.endEncoding()
        }
        var horizontal: UInt32 = 1
        if let blur = buffer.makeRenderCommandEncoder(
            descriptor: renderPass(target: second, clear: true)
        ) {
            blur.label = "Horizontal bloom"
            blur.setRenderPipelineState(bloomBlurPipeline)
            blur.setFragmentBytes(&settings, length: MemoryLayout<ShaderRenderSettings>.stride, index: 0)
            blur.setFragmentBytes(&horizontal, length: MemoryLayout<UInt32>.stride, index: 1)
            blur.setFragmentTexture(first, index: 0)
            blur.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            blur.endEncoding()
        }
        horizontal = 0
        if let blur = buffer.makeRenderCommandEncoder(
            descriptor: renderPass(target: first, clear: true)
        ) {
            blur.label = "Vertical bloom"
            blur.setRenderPipelineState(bloomBlurPipeline)
            blur.setFragmentBytes(&settings, length: MemoryLayout<ShaderRenderSettings>.stride, index: 0)
            blur.setFragmentBytes(&horizontal, length: MemoryLayout<UInt32>.stride, index: 1)
            blur.setFragmentTexture(second, index: 0)
            blur.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            blur.endEncoding()
        }
    }

    private func encodeTemporalAA(
        _ buffer: MTLCommandBuffer,
        current: MTLTexture,
        bloom: MTLTexture,
        history: MTLTexture,
        target: MTLTexture,
        frame: inout FrameUniforms,
        settings: inout ShaderRenderSettings
    ) {
        guard let encoder = buffer.makeRenderCommandEncoder(
            descriptor: renderPass(target: target, clear: true)
        ) else { return }
        encoder.label = "Temporal AA and bloom resolve"
        encoder.setRenderPipelineState(temporalPipeline)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&settings, length: MemoryLayout<ShaderRenderSettings>.stride, index: 1)
        encoder.setFragmentTexture(current, index: 0)
        encoder.setFragmentTexture(bloom, index: 1)
        encoder.setFragmentTexture(history, index: 2)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeComposite(
        _ buffer: MTLCommandBuffer,
        pass: MTLRenderPassDescriptor,
        source: MTLTexture,
        frame: inout FrameUniforms,
        settings: inout ShaderRenderSettings
    ) {
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Transparent local composite"
        encoder.setRenderPipelineState(compositePipeline)
        encoder.setFragmentBytes(
            &frame,
            length: MemoryLayout<FrameUniforms>.stride,
            index: 0
        )
        encoder.setFragmentBytes(
            &settings,
            length: MemoryLayout<ShaderRenderSettings>.stride,
            index: 1
        )
        encoder.setScissorRect(
            MTLScissorRect(
                x: 0,
                y: 0,
                width: source.width,
                height: source.height
            )
        )
        encoder.setFragmentTexture(source, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeDiagnosticFrameCapture(
        _ commandBuffer: MTLCommandBuffer,
        drawable: CAMetalDrawable,
        width: Int,
        height: Int
    ) {
        guard let path = diagnosticFramePath else { return }
        if diagnosticFrameDelay > 0 {
            diagnosticFrameDelay -= 1
            return
        }
        let bytesPerRow = ((max(width, 1) * 4 + 255) / 256) * 256
        guard let readback = device.makeBuffer(
                  length: bytesPerRow * max(height, 1),
                  options: .storageModeShared
              ),
              let blit = commandBuffer.makeBlitCommandEncoder()
        else { return }
        diagnosticFramePath = nil
        blit.label = "One-shot diagnostic final-frame readback"
        blit.copy(
            from: drawable.texture,
            sourceSlice: 0,
            sourceLevel: 0,
            sourceOrigin: .init(x: 0, y: 0, z: 0),
            sourceSize: .init(
                width: max(width, 1),
                height: max(height, 1),
                depth: 1
            ),
            to: readback,
            destinationOffset: 0,
            destinationBytesPerRow: bytesPerRow,
            destinationBytesPerImage: bytesPerRow * max(height, 1)
        )
        blit.endEncoding()
        let capturedReadback = DiagnosticReadback(readback)
        commandBuffer.addCompletedHandler { _ in
            Self.writeDiagnosticPNG(
                readback: capturedReadback,
                width: max(width, 1),
                height: max(height, 1),
                bytesPerRow: bytesPerRow,
                path: path
            )
        }
    }

    nonisolated private static func writeDiagnosticPNG(
        readback: DiagnosticReadback,
        width: Int,
        height: Int,
        bytesPerRow: Int,
        path: String
    ) {
        guard let provider = CGDataProvider(
                  dataInfo: nil,
                  data: readback.buffer.contents(),
                  size: readback.buffer.length,
                  releaseData: { _, _, _ in }
              ),
              let image = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: bytesPerRow,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGBitmapInfo(
                    rawValue:
                        CGImageAlphaInfo.premultipliedFirst.rawValue |
                        CGBitmapInfo.byteOrder32Little.rawValue
                  ),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ),
              let destination = CGImageDestinationCreateWithURL(
                  URL(fileURLWithPath: path) as CFURL,
                  UTType.png.identifier as CFString,
                  1,
                  nil
              )
        else { return }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }

    private func renderPass(target: MTLTexture, clear: Bool) -> MTLRenderPassDescriptor {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = clear ? .clear : .load
        pass.colorAttachments[0].storeAction = .store
        if clear { pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0) }
        return pass
    }

    private func allocateTextures(size: CGSize) {
        lastDrawableSize = size
        let width = max(1, Int(size.width))
        let height = max(1, Int(size.height))
        sceneTexture = makeTexture(width: width, height: height, label: "Unified local scene")
        hdrTexture = makeTexture(width: width, height: height, label: "Black-hole HDR")
        resolvedTexture = makeTexture(width: width, height: height, label: "TAA resolved")
        historyTexture = makeTexture(width: width, height: height, label: "TAA history")
        let bloomDivisor = settings.qualityPreset == .low ? 4 : 2
        bloomTextureA = makeTexture(
            width: max(1, width / bloomDivisor),
            height: max(1, height / bloomDivisor),
            label: "Bloom A"
        )
        bloomTextureB = makeTexture(
            width: max(1, width / bloomDivisor),
            height: max(1, height / bloomDivisor),
            label: "Bloom B"
        )
        resetTemporalHistory()
    }

    func loadSelectedImage(_ url: URL?) {
        guard let url else {
            selectedImageTexture = nil
            resetTemporalHistory()
            return
        }
        selectedImageTexture = try? MTKTextureLoader(device: device).newTexture(
            URL: url,
            options: [
                .SRGB: true,
                .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
                .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue)
            ]
        )
        resetTemporalHistory()
    }

    func loadProxyIcons(_ proxies: [DragVisualProxy]) {
        let icons = Array(proxies.prefix(12))
        guard !icons.isEmpty else {
            proxyIconTexture = nil
            return
        }
        let side = 64
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type2DArray
        descriptor.pixelFormat = .rgba8Unorm_srgb
        descriptor.width = side
        descriptor.height = side
        descriptor.arrayLength = icons.count
        descriptor.mipmapLevelCount = 1
        descriptor.storageMode = .shared
        descriptor.usage = [.shaderRead]
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            proxyIconTexture = nil
            return
        }
        let colourSpace = CGColorSpaceCreateDeviceRGB()
        for (slice, proxy) in icons.enumerated() {
            guard let image = proxy.icon.cgImage(
                forProposedRect: nil,
                context: nil,
                hints: nil
            ) else { continue }
            var pixels = [UInt8](repeating: 0, count: side * side * 4)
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
                context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            }
            pixels.withUnsafeBytes { bytes in
                guard let base = bytes.baseAddress else { return }
                texture.replace(
                    region: MTLRegionMake2D(0, 0, side, side),
                    mipmapLevel: 0,
                    slice: slice,
                    withBytes: base,
                    bytesPerRow: side * 4,
                    bytesPerImage: side * side * 4
                )
            }
        }
        texture.label = "Cached successful-drop icon proxies"
        proxyIconTexture = texture
        resetTemporalHistory()
    }

    func clearProxyIcons() {
        proxyIconTexture = nil
    }

    private func makeTexture(width: Int, height: Int, label: String) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead, .shaderWrite]
        descriptor.storageMode = .private
        let texture = device.makeTexture(descriptor: descriptor)
        texture?.label = label
        return texture
    }

    private func ensureParticleBuffer() {
        let capacity = max(1, min(Int(settings.particleCount), 2048))
        guard particleBuffer == nil || allocatedParticleCapacity < capacity else { return }
        allocatedParticleCapacity = capacity
        // Metal Particle is eight floats.
        particleBuffer = device.makeBuffer(
            length: capacity * MemoryLayout<Float>.stride * 8,
            options: .storageModeShared
        )
        particleBuffer?.label = "Reusable Hawking particles"
        if let particleBuffer {
            memset(particleBuffer.contents(), 0, particleBuffer.length)
        }
    }

    private func effectiveParticleCount() -> UInt32 {
        let base = reduceMotion
            ? min(settings.particleCount, 48)
            : min(settings.particleCount, 2048)
        return adaptivePressure >= 2 ? max(24, base / 2) : base
    }

    private func particleBurst(burst: Float) -> Float {
        let idle = displayedMass * 0.06
        guard burst > 0 else { return idle }
        return max(idle, sin(burst * .pi))
    }

    private func makeInteractionUniforms(viewSize: CGSize) -> InteractionUniforms {
        func metalPosition(_ point: CGPoint) -> SIMD2<Float> {
            SIMD2(
                Float(point.x / max(viewSize.width, 1)),
                Float(1 - point.y / max(viewSize.height, 1))
            )
        }
        return InteractionUniforms(
            currentPosition: metalPosition(interaction.current),
            previousPosition: metalPosition(interaction.previous),
            velocity: SIMD2(Float(interaction.velocity.dx), Float(-interaction.velocity.dy)),
            echo0: metalPosition(interaction.echo0),
            echo1: metalPosition(interaction.echo1),
            echo2: metalPosition(interaction.echo2),
            influenceAmount: Float(interaction.influence),
            stateChangeTime: Float(interaction.changedAt - startTime),
            isExternalDragActive: interaction.externalDragActive ? 1 : 0,
            cursorAfterimageEnabled:
                settings.cursorAfterimageEnabled && !reduceMotion ? 1 : 0
        )
    }

    private func makeDragOpticsUniforms(viewSize: CGSize) -> DragOpticsUniforms {
        let safeSize = CGSize(
            width: max(viewSize.width, 1),
            height: max(viewSize.height, 1)
        )
        return DragOpticsUniforms(
            sourcePosition: SIMD2(
                Float(interaction.current.x / safeSize.width),
                Float(1 - interaction.current.y / safeSize.height)
            ),
            textureSizePixels: SIMD2(64, 64),
            anchorPixels: SIMD2(32, 32),
            velocity: SIMD2(
                Float(interaction.velocity.dx / safeSize.width),
                Float(-interaction.velocity.dy / safeSize.height)
            ),
            intensity: 0.72,
            directSuppressionRadiusPixels: 34,
            enabled:
                settings.dragProxyRetrolensingEnabled &&
                interaction.externalDragActive &&
                proxyIconTexture != nil ? 1 : 0,
            itemCount: UInt32(proxyIconTexture?.arrayLength ?? 0)
        )
    }

    private func collapseProgress(now: TimeInterval) -> Float {
        guard let collapseStart else { return 0 }
        return Float(min(max((now - collapseStart) / 1.15, 0), 1))
    }

    private func burstProgress(now: TimeInterval) -> Float {
        guard let burstStart else { return 0 }
        return Float(min(max((now - burstStart) / 0.72, 0), 1))
    }

    private func publishDiagnostics(
        cpuStart: TimeInterval,
        now: TimeInterval,
        bloomSize: CGSize,
        particleCount: UInt32
    ) {
        diagnosticsFrames += 1
        let elapsed = now - diagnosticsEpoch
        guard elapsed >= 0.5 else { return }
        let diagnostics = RendererDiagnostics(
            fps: Double(diagnosticsFrames) / elapsed,
            cpuMilliseconds: (ProcessInfo.processInfo.systemUptime - cpuStart) * 1000,
            gpuMilliseconds: gpuTiming.latest(),
            activeResolution: lastDrawableSize,
            bloomResolution: bloomSize,
            geodesicSteps: adaptivePressure >= 4
                ? max(16, settings.geodesicSteps -
                      UInt32((adaptivePressure - 3) * 8))
                : settings.geodesicSteps,
            particleCount: particleCount,
            proxyCount:
                consumption?.detailedItemCount ?? ejection?.detailedItemCount ?? 0,
            cursorInstances: settings.cursorAfterimageEnabled ? 1 : 0,
            normalizedMass: displayedMass,
            quality: settings.qualityPreset.title
        )
        diagnosticsFrames = 0
        diagnosticsEpoch = now
        onDiagnostics?(diagnostics)
    }

    private func updateAdaptivePressure(view: MTKView) {
        let gpu = gpuTiming.latest()
        guard gpu > 0 else { return }
        let targetFPS = max(1, view.preferredFramesPerSecond)
        let budget = 1000.0 / Double(targetFPS)
        if gpu > budget * 1.08 {
            pressureFrames = max(0, pressureFrames) + 1
            if pressureFrames >= 20, adaptivePressure < 5 {
                adaptivePressure += 1
                pressureFrames = 0
                applyAdaptiveDrawableScale(view: view)
            }
        } else if gpu < budget * 0.62 {
            pressureFrames = min(0, pressureFrames) - 1
            if pressureFrames <= -120, adaptivePressure > 0 {
                adaptivePressure -= 1
                pressureFrames = 0
                applyAdaptiveDrawableScale(view: view)
            }
        } else {
            pressureFrames = 0
        }
        if adaptivePressure >= 5, interaction.influence <= 0,
           consumption == nil, ejection == nil, collapseStart == nil,
           burstStart == nil {
            view.preferredFramesPerSecond = 20
        }
    }

    private func applyAdaptiveDrawableScale(view: MTKView) {
        guard adaptivePressure == 3 || adaptivePressure == 2 ||
              adaptivePressure == 4 else { return }
        let pressureScale: CGFloat = adaptivePressure >= 3 ? 0.78 : 1.0
        let qualityScale = CGFloat(settings.internalRenderScale)
        let backing = view.window?.backingScaleFactor ?? 1
        let size = CGSize(
            width: max(1, view.bounds.width * backing * qualityScale * pressureScale),
            height: max(1, view.bounds.height * backing * qualityScale * pressureScale)
        )
        if abs(view.drawableSize.width - size.width) > 2 {
            view.drawableSize = size
            resetTemporalHistory()
        }
    }
}
