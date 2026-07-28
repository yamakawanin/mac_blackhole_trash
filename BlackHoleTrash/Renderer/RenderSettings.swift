import Foundation

enum AppearancePreset: String, CaseIterable, Identifiable, Codable {
    case `default`, gargantua, quasar, m87, blazar, inferno, pureLens, zen
    var id: String { rawValue }
    var title: String {
        switch self {
        case .default: "Default"
        case .gargantua: "Gargantua"
        case .quasar: "Quasar"
        case .m87: "M87-style"
        case .blazar: "Blazar"
        case .inferno: "Inferno"
        case .pureLens: "Pure Lens"
        case .zen: "Zen"
        }
    }
}

enum RenderDebugMode: String, CaseIterable, Identifiable, Codable {
    case none
    case cursorSource
    case cursorHistoricalSource
    case cursorDelay
    case cursorPathOrder
    case cursorOpticalAlpha
    case cursorDirectSuppression
    case cursorTravelTime
    case cursorOrbitCount
    case cursorClassification
    case cursorLocalCoordinates
    case gravitationalAcceleration
    case angularMomentum
    case tidalStress
    case breakupThreshold
    case fragmentHierarchy
    case particleVelocity
    case horizonExtinction
    case redshiftFactor
    case absorptionEventState
    case transactionVersusVisualState
    case rayStatus
    case captureVersusEscape
    case geodesicStepCount
    case impactParameter
    case criticalImpactRatio
    case minimumRadius
    case accumulatedAngle
    case orbitCount
    case periapsisStatus
    case backgroundPlaneHit
    case returningForegroundPlaneHit
    case uvDisplacement
    case zeroMassIdentityDifference
    case dragSource
    case dragForegroundUV
    case dragOpticalAlpha
    case safeRegion
    case logicalCenter
    case visualCenter
    case dropTargetCenter
    case currentVelocity
    case desiredVelocity
    case boundaryForce
    case interactionSlowdown
    case movementState
    case absorptionAnchor
    case diskNormal
    case diskTilt
    case diskPrecession
    case diskNutation
    case alignmentForce

    var id: String { rawValue }
    var shaderValue: UInt32 {
        UInt32(Self.allCases.firstIndex(of: self) ?? 0)
    }
}

struct RenderSettings: Codable, Equatable {
    var appearancePreset: AppearancePreset = .default
    var qualityPreset: QualityPreset = .high
    var absorptionQualityPreset: QualityPreset = .high
    var lensingEnabled = true
    var referenceRK4Mode = false
    var holeRadius: Float = 0.02
    var lensDepth: Float = 13
    var starGain: Float = 0.25
    var diskInner: Float = 1.8
    var diskOuter: Float = 8
    var diskInclination: Float = 1.5
    var diskRoll: Float = 0.35
    var diskEmission: Float = 2.2
    var diskOpacity: Float = 0.9
    var diskTemperature: Float = 5500
    var dopplerMix: Float = 0.6
    var beamingExponent: Float = 2.5
    var diskSpeed: Float = 5
    var diskWinding: Float = 7
    var diskContrast: Float = 1.6
    var exposure: Float = 1.4
    var bloomThreshold: Float = 0.8
    var bloomIntensity: Float = 0.45
    var bloomRadius: Float = 8
    var particleCount: UInt32 = 384
    var geodesicSteps: UInt32 = 256
    var internalRenderScale: Float = 1
    var cursorAfterimageEnabled = true
    var cursorDelayEnabled = true
    var cursorDelayStrength: Float = 1
    var cursorAfterimageIntensity: Float = 0.72
    var dragProxyRetrolensingEnabled = true
    var autonomousMovementEnabled = true
    var movementSpeedPreset: MovementSpeedPreset = .natural
    var localPerturbationEnabled = true
    var precessionEnabled = true
    var diskTiltDegrees: Float = 3.5
    var precessionSpeed: Float = 0.18
    var nutationDegrees: Float = 0.5
    var absorptionAnimationEnabled = true
    var absorptionCaptureStrength: Float = 1
    var tidalDeformationStrength: Float = 1
    var fragmentationAmount: Float = 1
    var absorptionParticleAmount: Float = 1
    var absorptionRedshiftStrength: Float = 1
    var absorptionTimeSlowingStrength: Float = 1
    var absorptionDurationMultiplier: Float = 1
    var absorptionResponseStrength: Float = 1
    var debugMode: RenderDebugMode = .none
    var diagnosticsEnabled = false

    mutating func apply(_ preset: AppearancePreset) {
        appearancePreset = preset
        switch preset {
        case .default, .inferno:
            diskTemperature = 5500; diskInclination = 1.5; diskRoll = 0.35
            diskInner = 1.8; diskOuter = 8; diskOpacity = 0.9
            dopplerMix = 0.6; beamingExponent = 2.5; diskEmission = 2.2
            diskContrast = 1.6; diskWinding = 7; diskSpeed = 5; exposure = 1.4
        case .gargantua:
            diskTemperature = 4500; diskInclination = 1.52; diskRoll = 0.1
            diskInner = 2.2; diskOuter = 7; diskOpacity = 0.85
            dopplerMix = 0.35; beamingExponent = 2; diskEmission = 1.4
            diskContrast = 0.5; exposure = 1.2
        case .quasar:
            diskTemperature = 15000; diskInclination = 1.3; diskInner = 3
            diskOuter = 14; diskOpacity = 0.35; dopplerMix = 1
            beamingExponent = 4; diskEmission = 1.2; diskContrast = 1.3
            diskWinding = 8; exposure = 0.8
        case .m87:
            diskTemperature = 3800; diskInclination = 0.55; diskRoll = -0.3
            diskInner = 2.2; diskOuter = 6; diskOpacity = 0.45
            dopplerMix = 0.9; beamingExponent = 3.5; diskEmission = 1.6
            diskContrast = 0.4; diskWinding = 3; diskSpeed = 2.5; exposure = 1.1
        case .blazar:
            diskTemperature = 18000; diskInclination = 1.05; diskRoll = 0.55
            diskInner = 3; diskOuter = 16; diskOpacity = 0.3; dopplerMix = 1
            beamingExponent = 5; diskEmission = 1; diskContrast = 1.5
            diskWinding = 9; diskSpeed = 6; exposure = 0.75
        case .pureLens:
            diskEmission = 0; diskOpacity = 0; starGain = 0.6
            dopplerMix = 1; exposure = 1
        case .zen:
            diskTemperature = 7000; diskInclination = 1.45; diskRoll = 0.15
            diskInner = 3.5; diskOuter = 7; diskOpacity = 0.4
            dopplerMix = 0.5; beamingExponent = 2; diskEmission = 0.5
            diskContrast = 0.3; diskWinding = 3; diskSpeed = 1.5; exposure = 0.7
        }
    }

    mutating func applyQuality(_ preset: QualityPreset) {
        qualityPreset = preset
        geodesicSteps = preset.geodesicSteps
        internalRenderScale = preset.renderScale
        switch preset {
        case .low: particleCount = 128; bloomRadius = min(bloomRadius, 5)
        case .medium: particleCount = 256
        case .high, .originalGhosttyMatch: particleCount = 384
        case .ultra: particleCount = 768
        }
    }
}
