/*
 GPU file-matter pass. Successful filesystem transactions alone may activate
 this shader; it never owns or mutates source files.
*/
#include "SharedTypes.h"

struct FileFragmentRaster {
    float4 position [[position]];
    float2 iconUV;
    float redshift;
    float opacity;
    uint slice;
};

struct FileDustRaster {
    float4 position [[position]];
    float pointSize [[point_size]];
    float redshift;
    float opacity;
    float hue;
};

static float absorptionHash(uint value) {
    value ^= value >> 16;
    value *= 0x7feb352d;
    value ^= value >> 15;
    value *= 0x846ca68b;
    value ^= value >> 16;
    return float(value & 0x00ffffff) / float(0x01000000);
}

static float2 absorptionOrbit(
    uint id,
    constant FrameUniforms &frame,
    constant FileAbsorptionUniforms &event,
    float progress
) {
    float2 initial = event.sourcePosition - frame.blackHoleCenter;
    float initialRadius = max(length(initial), 0.07);
    float initialAngle = atan2(initial.y, initial.x);
    float2 tangent = float2(-initial.y, initial.x) / initialRadius;
    float angularMomentum = dot(event.inheritedVelocity, tangent) *
        initialRadius;
    float randomSpin = (absorptionHash(id * 19u + 7u) - 0.5) * 0.85;
    float angle = initialAngle +
        (angularMomentum * 0.42 + randomSpin + 2.2) *
        (progress + progress * progress * 2.8);
    float radialJitter = (absorptionHash(id * 41u + 3u) - 0.5) *
        smoothstep(0.38, 0.78, progress) * 0.035;
    float radius = mix(initialRadius, 0.012, progress * progress) + radialJitter;
    return frame.blackHoleCenter + float2(cos(angle), sin(angle)) * radius;
}

vertex FileFragmentRaster fileFragmentVertex(
    constant FrameUniforms &frame [[buffer(0)]],
    constant FileAbsorptionUniforms &event [[buffer(1)]],
    uint vertexID [[vertex_id]]
) {
    const uint verticesPerFragment = 6u;
    uint fragmentID = vertexID / verticesPerFragment;
    uint cornerID = vertexID % verticesPerFragment;
    uint fragments = max(event.fragmentsPerItem, 1u);
    uint item = min(fragmentID / fragments, max(event.itemCount, 1u) - 1u);
    uint local = fragmentID % fragments;
    const float2 corners[6] = {
        float2(-1,-1), float2(1,-1), float2(-1,1),
        float2(-1,1), float2(1,-1), float2(1,1)
    };
    float2 corner = corners[cornerID];
    float progress = saturate(event.progress);
    float2 center = absorptionOrbit(fragmentID, frame, event, progress);
    float2 radial = normalize(center - frame.blackHoleCenter + 1e-5);
    float2 tangent = float2(-radial.y, radial.x);
    float tidal = smoothstep(0.18, 0.58, progress);
    float breakup = smoothstep(0.36, 0.70, progress);
    float fragmentScale = mix(1.0, 0.38, breakup);
    float2 sizePixels = float2(
        mix(7.0, 13.0, tidal),
        mix(7.0, 3.8, tidal)
    ) * fragmentScale;
    float2 localOffset = radial * corner.x * sizePixels.x +
        tangent * corner.y * sizePixels.y;
    localOffset /= max(frame.resolution, float2(1.0));
    center += localOffset;

    uint columns = 6u;
    uint row = local / columns;
    uint column = local % columns;
    float2 cell = float2(float(column), float(row)) / float2(6.0, 4.0);
    float2 iconUV = cell + (corner * 0.5 + 0.5) / float2(6.0, 4.0);
    float horizon = smoothstep(0.80, 1.0, progress);

    FileFragmentRaster out;
    out.position = float4(center.x * 2.0 - 1.0, 1.0 - center.y * 2.0, 0, 1);
    out.iconUV = iconUV;
    out.redshift = horizon;
    out.opacity = 1.0 - smoothstep(0.88, 1.0, progress);
    out.slice = item;
    return out;
}

fragment half4 fileFragmentFragment(
    FileFragmentRaster in [[stage_in]],
    texture2d_array<half> iconTexture [[texture(0)]]
) {
    constexpr sampler iconSampler(
        coord::normalized, address::clamp_to_edge, filter::linear
    );
    float4 icon = float4(iconTexture.sample(iconSampler, in.iconUV, in.slice));
    float3 shifted = mix(icon.rgb, float3(0.55, 0.025, 0.005), in.redshift);
    float alpha = icon.a * in.opacity;
    return half4(half3(shifted * alpha), half(alpha));
}

vertex FileDustRaster fileDustVertex(
    constant FrameUniforms &frame [[buffer(0)]],
    constant FileAbsorptionUniforms &event [[buffer(1)]],
    uint id [[vertex_id]]
) {
    float p = saturate((event.progress - 0.34) / 0.66);
    float2 center = absorptionOrbit(id + 800u, frame, event, p);
    float angle = absorptionHash(id * 31u + 9u) * 6.2831853;
    float scatter = (1.0 - p) * absorptionHash(id * 13u + 2u) * 0.028;
    center += float2(cos(angle), sin(angle)) * scatter;
    FileDustRaster out;
    out.position = float4(center.x * 2.0 - 1.0, 1.0 - center.y * 2.0, 0, 1);
    out.pointSize = event.reduceMotion != 0 ? 0.0 :
        mix(1.0, 3.2, absorptionHash(id * 71u + 5u));
    out.redshift = smoothstep(0.74, 1.0, p);
    out.opacity = smoothstep(0.0, 0.12, p) *
        (1.0 - smoothstep(0.88, 1.0, p));
    out.hue = absorptionHash(id * 97u + 11u);
    return out;
}

fragment half4 fileDustFragment(
    FileDustRaster in [[stage_in]],
    float2 point [[point_coord]]
) {
    float alpha = (1.0 - smoothstep(0.18, 1.0, length(point - 0.5) * 2.0)) *
        in.opacity;
    float3 base = mix(float3(0.52, 0.74, 1.0), float3(0.95, 0.56, 0.18), in.hue);
    float3 shifted = mix(base, float3(0.62, 0.03, 0.005), in.redshift);
    return half4(half3(shifted * alpha), half(alpha));
}
