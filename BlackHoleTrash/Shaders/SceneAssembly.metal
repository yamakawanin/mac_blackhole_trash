/*
 Derived in part from ghostty-blackhole/blackhole.glsl.
 Copyright (c) 2026 s13k <s13k@pm.me>
 Licensed under the MIT License; see THIRD_PARTY_NOTICES.md.

 This pass is newly implemented for BlackHole Trash. It assembles every
 application-owned lensable element before the ported geodesic pass.
*/
#include "SharedTypes.h"

static float sceneHash(float2 p) {
    p = fract(p * float2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

fragment half4 sceneAssemblyFragment(
    RasterData in [[stage_in]],
    constant FrameUniforms &frame [[buffer(0)]],
    constant InteractionUniforms &interaction [[buffer(1)]],
    constant ShaderRenderSettings &settings [[buffer(2)]],
    constant CaptureUniforms &capture [[buffer(3)]],
    texture2d<half> capturedDesktopTexture [[texture(0)]],
    texture2d<half> selectedImageTexture [[texture(1)]],
    texture2d_array<half> proxyIconTexture [[texture(2)]]
) {
    constexpr sampler captureSampler(
        coord::normalized,
        address::clamp_to_edge,
        filter::linear
    );
    float2 uv = in.uv;
    float2 centered = uv - 0.5;
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 p = centered * float2(aspect, 1.0);

    // Live Desktop must never fall back to pixel-like stars: without a valid
    // capture frame the scene stays transparent instead of impersonating
    // gravitational lensing.
    float3 scene = 0.0;
    float alpha = 0.0;
    if (capture.proceduralActive != 0) {
        // Sparse antialiased point sources. The former implementation
        // coloured an entire 13×13-pixel hash cell, which visibly produced
        // square "pixels" once lensed.
        float2 cellCoordinate = uv * frame.resolution / 18.0;
        float2 grid = floor(cellCoordinate);
        float2 local = fract(cellCoordinate) - 0.5;
        float h = sceneHash(grid);
        float radius = mix(0.045, 0.14, sceneHash(grid + 3.9));
        float point = h > 0.965
            ? 1.0 - smoothstep(radius * 0.35, radius, length(local))
            : 0.0;
        float halo = h > 0.992
            ? exp(-length(local) * length(local) * 90.0) * 0.22
            : 0.0;
        float sparkle = point + halo;
        float3 colour = mix(
            float3(1.0, 0.72, 0.48),
            float3(0.62, 0.78, 1.0),
            sceneHash(grid + 7.3)
        );
        scene = colour * sparkle * (0.16 + settings.starGain * 0.32);
        alpha = max(scene.x, max(scene.y, scene.z));
    }
    if (capture.isActive != 0) {
        float2 captureUV = capture.uvOrigin + uv * capture.uvSize;
        float4 desktop = float4(
            capturedDesktopTexture.sample(captureSampler, captureUV)
        );
        scene = desktop.rgb;
        alpha = 1.0;
    } else if (capture.imageActive != 0) {
        float4 image = float4(selectedImageTexture.sample(captureSampler, uv));
        scene = image.rgb;
        alpha = image.a;
    }

    // Failed filesystem operations never cross the horizon. Their cached
    // proxies recoil outward and fade, making failure visually distinct from
    // successful consumption while the real error remains visible in AppKit.
    if (frame.ejectionProgress >= 0.0) {
        uint count = min(frame.proxyCount, 12u);
        float t = saturate(frame.ejectionProgress);
        for (uint item = 0; item < 12; ++item) {
            if (item >= count) break;
            float angle = float(item) * 0.62 + 0.35;
            float radius = mix(0.055, 0.42 + float(item % 3) * 0.018,
                               1.0 - pow(1.0 - t, 3.0));
            float2 proxyCenter = frame.blackHoleCenter +
                float2(cos(angle) / aspect, sin(angle)) * radius;
            float2 q = (uv - proxyCenter) * frame.resolution.y / 34.0;
            q.x *= mix(0.72, 1.0, t);
            float box = 1.0 - smoothstep(0.44, 0.50, max(abs(q.x), abs(q.y)));
            float3 proxyColour = float3(1.0, 0.28, 0.12);
            float iconAlpha = box;
            if (capture.proxyIconsActive != 0) {
                float4 icon = float4(
                    proxyIconTexture.sample(captureSampler, saturate(q + 0.5), item)
                );
                proxyColour = mix(icon.rgb, proxyColour, 0.28);
                iconAlpha = icon.a * box;
            }
            float opacity = iconAlpha * (1.0 - smoothstep(0.72, 1.0, t));
            scene = scene * (1.0 - opacity) + proxyColour * opacity;
            alpha = max(alpha, opacity);
        }
    }

    (void)p;
    return half4(half3(scene), half(saturate(alpha)));
}
