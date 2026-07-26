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
        float2 grid = floor(uv * frame.resolution / 13.0);
        float h = sceneHash(grid);
        float sparkle = h > 0.92 ? pow((h - 0.92) / 0.08, 5.0) : 0.0;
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

    // Finder retains the authoritative drag image. This subordinate proxy is
    // visual-only before release and disappears immediately on exit/cancel.
    if (interaction.isExternalDragActive != 0 &&
        interaction.influenceAmount > 0.001) {
        float2 toward = frame.blackHoleCenter - interaction.currentPosition;
        float distance = max(length(toward), 1e-5);
        float2 direction = toward / distance;
        float2 tangent = float2(-direction.y, direction.x);
        float pull = interaction.influenceAmount * 5.0 / frame.resolution.y;
        float orbit = sin(frame.time * 9.0) * interaction.influenceAmount *
            2.0 / frame.resolution.y;
        float2 proxyPosition = interaction.currentPosition +
            direction * pull + tangent * orbit;
        float2 q = (uv - proxyPosition) * frame.resolution.y / 38.0;
        q.x /= 1.0 + interaction.influenceAmount * 0.04;
        q.y *= 1.0 + interaction.influenceAmount * 0.02;
        float proxy = 1.0 - smoothstep(
            0.42,
            0.50,
            max(abs(q.x), abs(q.y))
        );
        float opacity = proxy * mix(0.12, 0.28, interaction.influenceAmount);
        float3 proxyTint = mix(
            float3(0.64, 0.79, 1.0),
            float3(1.0, 0.47, 0.12),
            interaction.influenceAmount
        );
        scene = scene * (1.0 - opacity) + proxyTint * opacity;
        alpha = max(alpha, opacity);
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
