import CoreGraphics
import simd

struct FrameUniforms {
    var resolution = SIMD2<Float>(1, 1)
    var time: Float = 0
    var deltaTime: Float = 0
    var frameIndex: UInt32 = 0
    var normalizedTrashMass: Float = 0
    var consumptionProgress: Float = -1
    var collapseProgress: Float = 0
    var reduceMotion: UInt32 = 0
    var historyValid: UInt32 = 0
    var particleBurst: Float = 0
    var padding: UInt32 = 0
    var proxyCount: UInt32 = 0
    var totalDropCount: UInt32 = 0
    var blackHoleCenter = SIMD2<Float>(0.5, 0.5)
    var interactionInfluence: Float = 0
    var ejectionProgress: Float = -1
}

struct InteractionUniforms {
    var currentPosition = SIMD2<Float>(repeating: 0)
    var previousPosition = SIMD2<Float>(repeating: 0)
    var velocity = SIMD2<Float>(repeating: 0)
    var echo0 = SIMD2<Float>(repeating: 0)
    var echo1 = SIMD2<Float>(repeating: 0)
    var echo2 = SIMD2<Float>(repeating: 0)
    var influenceAmount: Float = 0
    var stateChangeTime: Float = 0
    var isExternalDragActive: UInt32 = 0
    var cursorAfterimageEnabled: UInt32 = 1
}

struct CaptureUniforms {
    var uvOrigin = SIMD2<Float>(0, 0)
    var uvSize = SIMD2<Float>(1, 1)
    var isActive: UInt32 = 0
    var imageActive: UInt32 = 0
    var proxyIconsActive: UInt32 = 0
    var proceduralActive: UInt32 = 1
}

struct CursorOpticsUniforms {
    var textureSizePixels = SIMD2<Float>(64, 64)
    var hotspotPixels = SIMD2<Float>(4, 4)
    var directCursorPosition = SIMD2<Float>(-10, -10)
    var directSuppressionRadiusPixels: Float = 18
    var maximumDelay: Float = 1.6
    var intensity: Float = 0.26
    var sampleCount: UInt32 = UInt32(CursorOpticsState.delayBucketCount)
    var enabled: UInt32 = 1
    var debugMode: UInt32 = 0
    var padding: UInt32 = 0
}

struct ShaderRenderSettings {
    var holeRadius: Float
    var lensDepth: Float
    var starGain: Float
    var diskInner: Float
    var diskOuter: Float
    var diskInclination: Float
    var diskRoll: Float
    var diskEmission: Float
    var diskOpacity: Float
    var diskTemperature: Float
    var dopplerMix: Float
    var beamingExponent: Float
    var diskSpeed: Float
    var diskWinding: Float
    var diskContrast: Float
    var exposure: Float
    var bloomIntensity: Float
    var cursorIntensity: Float
    var bloomThreshold: Float
    var bloomRadius: Float
    var geodesicSteps: UInt32
    var particleCount: UInt32

    init(_ settings: RenderSettings) {
        holeRadius = settings.holeRadius
        lensDepth = settings.lensDepth
        starGain = settings.starGain
        diskInner = settings.diskInner
        diskOuter = settings.diskOuter
        diskInclination = settings.diskInclination
        diskRoll = settings.diskRoll
        diskEmission = settings.diskEmission
        diskOpacity = settings.diskOpacity
        diskTemperature = settings.diskTemperature
        dopplerMix = settings.dopplerMix
        beamingExponent = settings.beamingExponent
        diskSpeed = settings.diskSpeed
        diskWinding = settings.diskWinding
        diskContrast = settings.diskContrast
        exposure = settings.exposure
        bloomIntensity = settings.bloomIntensity
        cursorIntensity = settings.cursorAfterimageIntensity
        bloomThreshold = settings.bloomThreshold
        bloomRadius = settings.bloomRadius
        geodesicSteps = settings.geodesicSteps
        particleCount = settings.particleCount
    }
}
