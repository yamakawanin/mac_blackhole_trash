/*
 Newly implemented for BlackHole Trash.
 The black-hole physics remains derived from ghostty-blackhole/blackhole.glsl.
 Copyright (c) 2026 s13k <s13k@pm.me>
 Licensed under the MIT License; see THIRD_PARTY_NOTICES.md.
*/
#include "SharedTypes.h"

static float postQuinticCoverage(float value) {
    float x = saturate(value);
    return x * x * x * (x * (x * 6.0 - 15.0) + 10.0);
}

fragment half4 bloomExtractFragment(
    RasterData in [[stage_in]],
    constant ShaderRenderSettings &settings [[buffer(0)]],
    constant FrameUniforms &frame [[buffer(1)]],
    texture2d<half> hdrTexture [[texture(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 source = float4(hdrTexture.sample(s, in.uv));
    if (frame.normalizedTrashMass <= 1e-6) return half4(0.0);
    // ScreenCaptureKit supplies SDR desktop pixels in [0, 1]. Blooming those
    // pixels brightens white pages, text, and window chrome a second time
    // inside the transparent overlay. Extract only radiance above the SDR
    // ceiling, which is energy produced by the black-hole renderer itself.
    float3 bloomEnergy = max(source.rgb - float3(1.0), 0.0);
    float excessBrightness = max(
        bloomEnergy.r,
        max(bloomEnergy.g, bloomEnergy.b)
    );
    float hdrThreshold = max(
        0.01,
        (settings.bloomThreshold - 0.65) * 0.20
    );
    float weight = smoothstep(
        hdrThreshold,
        hdrThreshold + 0.16,
        excessBrightness
    );
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 p = (in.uv - frame.blackHoleCenter) * float2(aspect, 1.0);
    float shadow = max(
        settings.holeRadius * blackHoleVisualMassScale(
            frame.normalizedTrashMass,
            frame.collapseProgress
        ),
        0.003
    );
    float radius = length(p);
    float emissionBand =
        smoothstep(shadow * 1.02, shadow * 1.24, radius) *
        (1.0 - smoothstep(shadow * 3.4, shadow * 4.2, radius));
    weight *= emissionBand;
    float bloomAlpha = saturate(excessBrightness * weight);
    return half4(half3(bloomEnergy * weight), half(bloomAlpha));
}

fragment half4 bloomBlurFragment(
    RasterData in [[stage_in]],
    constant ShaderRenderSettings &settings [[buffer(0)]],
    constant uint &horizontal [[buffer(1)]],
    texture2d<half> sourceTexture [[texture(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 texel = 1.0 / float2(sourceTexture.get_width(), sourceTexture.get_height());
    float2 axis = horizontal != 0 ? float2(texel.x, 0.0) : float2(0.0, texel.y);
    float radius = clamp(settings.bloomRadius / 8.0, 0.25, 3.0);
    float4 colour = float4(sourceTexture.sample(s, in.uv)) * 0.227027;
    colour += float4(sourceTexture.sample(s, in.uv + axis * 1.384615 * radius)) * 0.316216;
    colour += float4(sourceTexture.sample(s, in.uv - axis * 1.384615 * radius)) * 0.316216;
    colour += float4(sourceTexture.sample(s, in.uv + axis * 3.230769 * radius)) * 0.070270;
    colour += float4(sourceTexture.sample(s, in.uv - axis * 3.230769 * radius)) * 0.070270;
    return half4(colour);
}

fragment half4 temporalAAFragment(
    RasterData in [[stage_in]],
    constant FrameUniforms &frame [[buffer(0)]],
    constant ShaderRenderSettings &settings [[buffer(1)]],
    texture2d<half> currentTexture [[texture(0)]],
    texture2d<half> bloomTexture [[texture(1)]],
    texture2d<half> historyTexture [[texture(2)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 texel = 1.0 / max(frame.resolution, float2(1.0));
    float4 current = float4(currentTexture.sample(s, in.uv));
    if (frame.normalizedTrashMass <= 1e-6) return half4(current);
    float4 bloom = float4(bloomTexture.sample(s, in.uv));
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 blackHoleOffset =
        (in.uv - frame.blackHoleCenter) * float2(aspect, 1.0);
    float shadow = max(
        settings.holeRadius * blackHoleVisualMassScale(
            frame.normalizedTrashMass,
            frame.collapseProgress
        ),
        0.003
    );
    bloom *= smoothstep(shadow * 1.04, shadow * 1.42, length(blackHoleOffset));
    current.rgb += bloom.rgb * settings.bloomIntensity;
    current.a = max(current.a, bloom.a * settings.bloomIntensity);
    float sceneChange = max(
        max(frame.consumptionProgress >= 0.0 ? 1.0 : 0.0,
            frame.ejectionProgress >= 0.0 ? 1.0 : 0.0),
        frame.collapseProgress > 0.0 ? 1.0 : 0.0
    );
    // Major motion rejects temporal history and uses a small spatial fallback
    // so jitter does not become visible while TAA is intentionally disabled.
    if (sceneChange > 0.5) {
        float4 spatial =
            float4(currentTexture.sample(s, in.uv + float2(texel.x, 0.0))) +
            float4(currentTexture.sample(s, in.uv - float2(texel.x, 0.0))) +
            float4(currentTexture.sample(s, in.uv + float2(0.0, texel.y))) +
            float4(currentTexture.sample(s, in.uv - float2(0.0, texel.y)));
        current = mix(current, spatial * 0.25, 0.18);
    }
    if (frame.historyValid == 0) {
        return half4(current);
    }

    float4 minimum = current;
    float4 maximum = current;
    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            float4 neighbour = float4(
                currentTexture.sample(s, in.uv + float2(x, y) * texel)
            );
            minimum = min(minimum, neighbour);
            maximum = max(maximum, neighbour);
        }
    }
    float4 history = clamp(
        float4(historyTexture.sample(s, in.uv)),
        minimum,
        maximum
    );
    float historyWeight = mix(0.84, 0.0, sceneChange);
    float4 rawHistory = float4(historyTexture.sample(s, in.uv));
    float colourDelta = max(
        max(abs(current.r - rawHistory.r), abs(current.g - rawHistory.g)),
        max(abs(current.b - rawHistory.b), abs(current.a - rawHistory.a))
    );
    float dynamicRejection = smoothstep(0.025, 0.16, colourDelta);
    float photonRing = 1.0 - smoothstep(
        shadow * 1.35,
        shadow * 2.25,
        length(blackHoleOffset)
    );
    historyWeight *= 1.0 - max(dynamicRejection, photonRing * 0.55);
    return half4(mix(current, history, historyWeight));
}

fragment half4 transparentCompositeFragment(
    RasterData in [[stage_in]],
    constant FrameUniforms &frame [[buffer(0)]],
    constant ShaderRenderSettings &settings [[buffer(1)]],
    texture2d<half> resolvedTexture [[texture(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 value = max(float4(resolvedTexture.sample(s, in.uv)), 0.0);
    // Preserve captured SDR desktop colours and premultiplied transparency
    // exactly. Only compress values above 1.0 from disk emission/bloom;
    // applying x/(1+x) to the entire desktop made the transparent local
    // overlay visibly grey at its edge.
    float alpha = saturate(value.a);
    if (alpha <= 1e-4) {
        return half4(0.0);
    }
    float3 straight = alpha > 1e-5 ? value.rgb / alpha : 0.0;
    straight = straight / (1.0 + max(straight - 1.0, 0.0));
    // Remove the last low-alpha TAA/bloom residue instead of allowing it to
    // appear as a white halo on the transparent window.
    float transparentCoverage = smoothstep(0.002, 0.02, alpha);
    // TAA and bloom run after the lens pass and can therefore spread colour
    // back outside its transparent support. Reconstruct the exact optical
    // bound here and fade every post-process contribution to exact zero.
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 offset =
        (in.uv - frame.blackHoleCenter) * float2(aspect, 1.0);
    float massScale = blackHoleVisualMassScale(
        frame.normalizedTrashMass,
        frame.collapseProgress
    );
    float shadowRadius = max(settings.holeRadius * massScale, 0.003);
    float diskSupportScale =
        max(settings.diskOuter, settings.diskInner + 0.5) /
        5.1961524 + 2.25;
    float support = shadowRadius * clamp(diskSupportScale, 4.25, 6.0);
    float edgePixels =
        max((support - length(offset)) * frame.resolution.y, 0.0);
    // A hard cut at a fixed inward pixel radius draws the support boundary as
    // a circle whenever the captured desktop differs even slightly from the
    // live desktop. Use a zero-slope quintic ramp instead. It starts at exact
    // transparency at the physical support edge and reaches full coverage
    // only after the lens displacement is already visually meaningful.
    float edgeFadePixels = clamp(
        support * frame.resolution.y * 0.12,
        18.0,
        48.0
    );
    float radialCoverage =
        postQuinticCoverage(edgePixels / max(edgeFadePixels, 1.0));
    float outputAlpha =
        alpha * transparentCoverage * radialCoverage;
    if (outputAlpha <= 1e-4) {
        return half4(0.0);
    }
    return half4(half3(straight * outputAlpha), half(outputAlpha));
}
