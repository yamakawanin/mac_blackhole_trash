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
    float4 debugValue;
    uint debugMode;
    uint slice;
};

struct FileDustRaster {
    float4 position [[position]];
    float pointSize [[point_size]];
    float redshift;
    float opacity;
    float hue;
    float speed;
    uint slice;
    uint debugMode;
};

struct AbsorptionParticle {
    float2 position;
    float2 velocity;
    float age;
    float seed;
    uint generation;
    uint padding;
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
    float capture = max(event.captureStrength, 0.0);
    float angle = initialAngle +
        (angularMomentum * 0.42 + randomSpin + 2.2 * capture) *
        (progress + progress * progress * 2.8);
    float radialJitter = (absorptionHash(id * 41u + 3u) - 0.5) *
        smoothstep(0.38, 0.78, progress) * 0.035;
    float radius = mix(
        initialRadius,
        0.012,
        saturate(progress * progress * capture)
    ) + radialJitter;
    return frame.blackHoleCenter + float2(cos(angle), sin(angle)) * radius;
}

kernel void fileAbsorptionUpdateKernel(
    device AbsorptionParticle *particles [[buffer(0)]],
    constant FrameUniforms &frame [[buffer(1)]],
    constant FileAbsorptionUniforms &event [[buffer(2)]],
    uint id [[thread_position_in_grid]]
) {
    if (id >= event.fineParticleCount || id >= 1500u) return;
    AbsorptionParticle particle = particles[id];
    float seed = absorptionHash(id * 97u + event.generation);
    if (particle.generation != event.generation || event.progress < 0.08) {
        float angle = absorptionHash(id * 31u + 9u) * 6.2831853;
        float2 radial = float2(cos(angle), sin(angle));
        float2 inherited = event.inheritedVelocity *
            mix(0.45, 1.15, absorptionHash(id * 17u + 5u));
        particle.position = event.sourcePosition +
            radial * absorptionHash(id * 43u + 3u) * 0.014;
        particle.velocity = inherited + radial *
            mix(0.008, 0.055, absorptionHash(id * 71u + 1u));
        particle.age = 0.0;
        particle.seed = seed;
        particle.generation = event.generation;
    } else {
        float dt = min(max(frame.deltaTime, 0.0), 1.0 / 30.0) * 0.5;
        for (uint substep = 0; substep < 2u; ++substep) {
            float2 toCentre = frame.blackHoleCenter - particle.position;
            float radiusSquared = dot(toCentre, toCentre) + 0.00042;
            float inverseRadius = rsqrt(radiusSquared);
            float2 gravity = toCentre * inverseRadius * inverseRadius *
                inverseRadius * (0.0012 * max(event.captureStrength, 0.0));
            float2 tangent = float2(-toCentre.y, toCentre.x) * inverseRadius;
            float turbulence = sin(
                particle.seed * 91.0 + particle.age * 17.0
            ) * 0.00018;
            particle.velocity += (gravity + tangent * turbulence) * dt;
            particle.position += particle.velocity * dt;
            particle.age += dt;
        }
    }
    if (!all(isfinite(particle.position)) ||
        !all(isfinite(particle.velocity))) {
        particle.position = event.sourcePosition;
        particle.velocity = 0.0;
        particle.age = 0.0;
    }
    particles[id] = particle;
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
    float rawProgress = saturate(event.progress);
    float late = saturate((rawProgress - 0.72) / 0.28);
    float slowedLate = pow(
        late,
        1.0 + max(event.timeSlowingStrength, 0.0) * 1.25
    );
    float progress = rawProgress < 0.72
        ? rawProgress : 0.72 + 0.28 * slowedLate;
    float2 center = absorptionOrbit(fragmentID, frame, event, progress);
    float2 radial = normalize(center - frame.blackHoleCenter + 1e-5);
    float2 tangent = float2(-radial.y, radial.x);
    float tidal = smoothstep(0.18, 0.58, progress) *
        max(event.tidalStrength, 0.0);
    float breakupStart = mix(0.58, 0.28, saturate(event.fragmentationAmount * 0.5));
    float breakup = smoothstep(breakupStart, 0.72, progress);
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
    out.redshift = saturate(horizon * event.redshiftStrength);
    out.opacity = 1.0 - smoothstep(0.88, 1.0, progress);
    float distance = max(length(center - frame.blackHoleCenter), 1e-4);
    float angularMomentum = abs(
        dot(event.inheritedVelocity, float2(-radial.y, radial.x)) * distance
    );
    out.debugValue = float4(
        saturate(0.0025 / (distance * distance)),
        saturate(angularMomentum * 4.0),
        saturate(tidal * 0.7),
        breakup
    );
    out.debugMode = event.debugMode;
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
    if (in.debugMode >= 11u && in.debugMode <= 20u) {
        float value = 0.0;
        if (in.debugMode == 11u) value = in.debugValue.x;
        if (in.debugMode == 12u) value = in.debugValue.y;
        if (in.debugMode == 13u) value = in.debugValue.z;
        if (in.debugMode == 14u) value = in.debugValue.w;
        if (in.debugMode == 15u) value = fract(float(in.slice) * 0.381966);
        if (in.debugMode == 17u) value = in.redshift;
        if (in.debugMode == 18u) value = in.redshift;
        if (in.debugMode == 19u) value = saturate(float(in.debugMode - 10u) / 10.0);
        if (in.debugMode == 20u) value = 1.0;
        float3 debugColour = mix(
            float3(0.05, 0.18, 1.0),
            float3(1.0, 0.08, 0.02),
            value
        );
        return half4(half3(debugColour * alpha), half(alpha));
    }
    return half4(half3(shifted * alpha), half(alpha));
}

vertex FileDustRaster fileDustVertex(
    constant FrameUniforms &frame [[buffer(0)]],
    constant FileAbsorptionUniforms &event [[buffer(1)]],
    const device AbsorptionParticle *particles [[buffer(2)]],
    uint id [[vertex_id]]
) {
    AbsorptionParticle particle = particles[id];
    float p = saturate((event.progress - 0.34) / 0.66);
    float2 center = particle.position;
    FileDustRaster out;
    out.position = float4(center.x * 2.0 - 1.0, 1.0 - center.y * 2.0, 0, 1);
    out.pointSize = event.reduceMotion != 0 ? 0.0 :
        mix(1.0, 3.2, absorptionHash(id * 71u + 5u));
    out.redshift = smoothstep(0.74, 1.0, p);
    out.opacity = smoothstep(0.0, 0.12, p) *
        (1.0 - smoothstep(0.88, 1.0, p));
    out.hue = absorptionHash(id * 97u + 11u);
    out.speed = saturate(length(particle.velocity) * 3.5);
    out.slice = id % max(event.itemCount, 1u);
    out.debugMode = event.debugMode;
    return out;
}

fragment half4 fileDustFragment(
    FileDustRaster in [[stage_in]],
    float2 point [[point_coord]],
    texture2d_array<half> iconTexture [[texture(0)]]
) {
    float alpha = (1.0 - smoothstep(0.18, 1.0, length(point - 0.5) * 2.0)) *
        in.opacity;
    constexpr sampler iconSampler(
        coord::normalized, address::clamp_to_edge, filter::linear
    );
    float2 colourUV = float2(fract(in.hue * 7.13), fract(in.hue * 13.71));
    float3 iconColour = float3(
        iconTexture.sample(iconSampler, colourUV, in.slice).rgb
    );
    float3 base = mix(
        iconColour,
        float3(0.95, 0.56, 0.18),
        0.18 + in.hue * 0.12
    );
    float3 shifted = mix(base, float3(0.62, 0.03, 0.005), in.redshift);
    if (in.debugMode == 16u) {
        shifted = mix(float3(0.05, 0.3, 1.0), float3(1.0, 0.05, 0.02), in.speed);
    }
    return half4(half3(shifted * alpha), half(alpha));
}
