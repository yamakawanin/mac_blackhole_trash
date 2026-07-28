/*
 Derived in part from ghostty-blackhole/blackhole.glsl.
 Copyright (c) 2026 s13k <s13k@pm.me>
 Licensed under the MIT License; see THIRD_PARTY_NOTICES.md.
*/
#ifndef BlackHoleTrash_SharedTypes_h
#define BlackHoleTrash_SharedTypes_h

#include <metal_stdlib>
using namespace metal;

struct RasterData {
    float4 position [[position]];
    float2 uv;
};

struct FrameUniforms {
    float2 resolution;
    float time;
    float deltaTime;
    uint frameIndex;
    float normalizedTrashMass;
    float consumptionProgress;
    float collapseProgress;
    uint reduceMotion;
    uint historyValid;
    float particleBurst;
    uint padding;
    uint proxyCount;
    uint totalDropCount;
    float2 blackHoleCenter;
    float interactionInfluence;
    float ejectionProgress;
};

struct InteractionUniforms {
    float2 currentPosition;
    float2 previousPosition;
    float2 velocity;
    float2 echo0;
    float2 echo1;
    float2 echo2;
    float influenceAmount;
    float stateChangeTime;
    uint isExternalDragActive;
    uint cursorAfterimageEnabled;
};

struct CaptureUniforms {
    float2 uvOrigin;
    float2 uvSize;
    uint isActive;
    uint imageActive;
    uint proxyIconsActive;
    uint proceduralActive;
};

struct CursorDelaySample {
    float4 positionAndVisibility;
};

struct CursorOpticsUniforms {
    float2 textureSizePixels;
    float2 hotspotPixels;
    float2 directCursorPosition;
    float directSuppressionRadiusPixels;
    float maximumDelay;
    float intensity;
    uint sampleCount;
    uint enabled;
    uint debugMode;
    uint padding;
};

struct DragOpticsUniforms {
    float2 sourcePosition;
    float2 textureSizePixels;
    float2 anchorPixels;
    float2 velocity;
    float intensity;
    float directSuppressionRadiusPixels;
    uint enabled;
    uint itemCount;
};

struct FileAbsorptionUniforms {
    float2 sourcePosition;
    float2 inheritedVelocity;
    float progress;
    uint itemCount;
    uint fragmentsPerItem;
    uint fineParticleCount;
    uint phase;
    uint reduceMotion;
    float captureStrength;
    float tidalStrength;
    float fragmentationAmount;
    float redshiftStrength;
    float timeSlowingStrength;
    float responseStrength;
    float horizonRadius;
    uint debugMode;
    uint generation;
};

struct ShaderRenderSettings {
    float holeRadius;
    float lensDepth;
    float starGain;
    float diskInner;
    float diskOuter;
    float diskInclination;
    float diskRoll;
    float diskEmission;
    float diskOpacity;
    float diskTemperature;
    float dopplerMix;
    float beamingExponent;
    float diskSpeed;
    float diskWinding;
    float diskContrast;
    float exposure;
    float bloomIntensity;
    float cursorIntensity;
    float bloomThreshold;
    float bloomRadius;
    uint geodesicSteps;
    uint particleCount;
    float diskTiltRadians;
    float precessionSpeed;
    float nutationRadians;
    uint precessionEnabled;
    uint lensingEnabled;
};

static inline float blackHoleVisualMassScale(
    float normalizedMass,
    float collapseProgress
) {
    float scale = mix(0.85, 1.42, saturate(normalizedMass));
    if (collapseProgress > 0.0) {
        scale *= mix(
            1.0,
            0.18,
            smoothstep(0.2, 1.0, collapseProgress)
        );
    }
    return scale;
}

#endif
