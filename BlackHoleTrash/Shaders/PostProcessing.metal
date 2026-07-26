/*
 Newly implemented for BlackHole Trash.
 The black-hole physics remains derived from ghostty-blackhole/blackhole.glsl.
 Copyright (c) 2026 s13k <s13k@pm.me>
 Licensed under the MIT License; see THIRD_PARTY_NOTICES.md.
*/
#include "SharedTypes.h"

fragment half4 bloomExtractFragment(
    RasterData in [[stage_in]],
    constant ShaderRenderSettings &settings [[buffer(0)]],
    constant FrameUniforms &frame [[buffer(1)]],
    texture2d<half> hdrTexture [[texture(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 source = float4(hdrTexture.sample(s, in.uv));
    float brightness = max(source.r, max(source.g, source.b));
    float weight = smoothstep(
        settings.bloomThreshold,
        settings.bloomThreshold + 0.35,
        brightness
    );
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 p = (in.uv - frame.blackHoleCenter) * float2(aspect, 1.0);
    float shadow = max(settings.holeRadius, 0.025) *
        mix(0.68, 1.42, frame.normalizedTrashMass);
    weight *= smoothstep(shadow * 1.05, shadow * 1.38, length(p));
    return half4(half3(source.rgb * weight), half(source.a * weight));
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
    float4 bloom = float4(bloomTexture.sample(s, in.uv));
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 blackHoleOffset =
        (in.uv - frame.blackHoleCenter) * float2(aspect, 1.0);
    float shadow = max(settings.holeRadius, 0.025) *
        mix(0.68, 1.42, frame.normalizedTrashMass);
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
    texture2d<half> resolvedTexture [[texture(0)]]
) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float4 value = max(float4(resolvedTexture.sample(s, in.uv)), 0.0);
    // Tone-map HDR while retaining premultiplied transparency.
    float alpha = saturate(value.a);
    float3 straight = alpha > 1e-5 ? value.rgb / alpha : 0.0;
    straight = straight / (1.0 + straight);
    return half4(half3(straight * alpha), half(alpha));
}
