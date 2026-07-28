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
    float2 sourceUV;
    float speed;
    uint slice;
    uint debugMode;
};

struct FileTrailRaster {
    float4 position [[position]];
    float2 sourceUV;
    float redshift;
    float opacity;
    uint slice;
};

struct AbsorptionParticle {
    float2 position;
    float2 velocity;
    float2 sourceUV;
    float size;
    float age;
    float lifetime;
    float angularMomentum;
    float opacity;
    float redshift;
    float trailLength;
    uint seed;
    uint state;
    uint generation;
};

static float absorptionHash(uint value) {
    value ^= value >> 16;
    value *= 0x7feb352d;
    value ^= value >> 15;
    value *= 0x846ca68b;
    value ^= value >> 16;
    return float(value & 0x00ffffff) / float(0x01000000);
}

kernel void fileAbsorptionUpdateKernel(
    device AbsorptionParticle *particles [[buffer(0)]],
    constant FrameUniforms &frame [[buffer(1)]],
    constant FileAbsorptionUniforms &event [[buffer(2)]],
    uint id [[thread_position_in_grid]]
) {
    uint largeCount = event.itemCount * event.fragmentsPerItem;
    uint totalCount = min(largeCount + event.fineParticleCount, 2048u);
    if (id >= totalCount) return;
    bool isLargeFragment = id < largeCount;
    AbsorptionParticle particle = particles[id];
    uint seedValue = id * 97u + event.generation;
    float seed = absorptionHash(seedValue);
    if (particle.generation != event.generation || event.progress < 0.08) {
        float2 sourceUV;
        if (isLargeFragment) {
            uint local = id % max(event.fragmentsPerItem, 1u);
            uint columns = 6u;
            uint rows = max(
                (event.fragmentsPerItem + columns - 1u) / columns,
                1u
            );
            sourceUV = (
                float2(float(local % columns), float(local / columns)) + 0.5
            ) / float2(float(columns), float(rows));
        } else {
            sourceUV = float2(
                absorptionHash(seedValue * 31u + 9u),
                absorptionHash(seedValue * 43u + 3u)
            );
        }
        float2 iconOffset = (sourceUV - 0.5) *
            float2(64.0 / max(frame.resolution.x, 1.0),
                   64.0 / max(frame.resolution.y, 1.0));
        float angle = absorptionHash(seedValue * 17u + 5u) * 6.2831853;
        float2 radial = float2(cos(angle), sin(angle));
        float2 inherited = event.inheritedVelocity *
            mix(0.72, 1.08, absorptionHash(seedValue * 19u + 7u));
        particle.position = event.sourcePosition + iconOffset;
        particle.velocity = inherited + radial *
            mix(
                isLargeFragment ? 0.001 : 0.004,
                isLargeFragment ? 0.012 : 0.036,
                absorptionHash(seedValue * 71u + 1u)
            );
        particle.sourceUV = sourceUV;
        particle.size = isLargeFragment ? 1.0 :
            mix(1.0, 3.2, absorptionHash(seedValue * 83u + 5u));
        particle.age = 0.0;
        particle.lifetime = mix(0.72, 1.35, seed);
        float2 relative = particle.position - frame.blackHoleCenter;
        particle.angularMomentum =
            relative.x * particle.velocity.y -
            relative.y * particle.velocity.x;
        particle.opacity = 1.0;
        particle.redshift = 0.0;
        particle.trailLength = 0.0;
        particle.seed = seedValue;
        particle.state = isLargeFragment ? 1u : 2u;
        particle.generation = event.generation;
    } else {
        float frameStep = min(max(frame.deltaTime, 0.0), 1.0 / 60.0);
        float dt = frameStep / 3.0;
        for (uint substep = 0; substep < 3u; ++substep) {
            float2 toCentre = frame.blackHoleCenter - particle.position;
            float radiusSquared = dot(toCentre, toCentre) + 0.00042;
            float inverseRadius = rsqrt(radiusSquared);
            float2 gravity = toCentre * inverseRadius * inverseRadius *
                inverseRadius * (0.0012 * max(event.captureStrength, 0.0));
            float2 tangent = float2(-toCentre.y, toCentre.x) * inverseRadius;
            float turbulence = sin(
                float(particle.seed) * 0.00091 + particle.age * 17.0
            ) * (particle.state == 1u ? 0.000035 : 0.00016);
            float precession = frame.time * 0.10472;
            float2 diskDirection = float2(cos(precession), sin(precession));
            float2 diskNormal = float2(-diskDirection.y, diskDirection.x);
            float alignment = smoothstep(0.38, 0.82, event.progress) *
                (particle.state == 1u ? 0.55 : 0.24);
            float2 alignmentAcceleration = -diskNormal *
                dot(particle.velocity, diskNormal) * alignment;
            float radius = sqrt(max(dot(toCentre, toCentre), 1e-8));
            float lapse = sqrt(max(
                0.0,
                1.0 - event.horizonRadius / max(radius, 1e-5)
            ));
            float visibleRate = mix(
                1.0,
                max(pow(lapse, 1.4), 0.08),
                saturate(event.timeSlowingStrength)
            );
            particle.velocity += (
                gravity + tangent * turbulence + alignmentAcceleration
            ) * dt;
            particle.velocity *= 1.0 - min(dt * 0.08, 0.02);
            particle.position += particle.velocity * dt * visibleRate;
            particle.age += dt * visibleRate;
        }
        float2 relative = particle.position - frame.blackHoleCenter;
        float radius = max(length(relative), 1e-5);
        float lapse = sqrt(max(
            0.0,
            1.0 - event.horizonRadius / radius
        ));
        particle.redshift = saturate((1.0 - lapse) * event.redshiftStrength);
        float horizonExtinction = smoothstep(
            event.horizonRadius,
            event.horizonRadius * 1.38,
            radius
        );
        particle.opacity = horizonExtinction *
            pow(max(lapse, 0.0), 2.5);
        particle.trailLength = clamp(
            length(particle.velocity) * 42.0,
            0.5,
            8.0
        );
        particle.angularMomentum =
            relative.x * particle.velocity.y -
            relative.y * particle.velocity.x;
    }
    if (!all(isfinite(particle.position)) ||
        !all(isfinite(particle.velocity))) {
        particle.position = event.sourcePosition;
        particle.velocity = 0.0;
        particle.age = 0.0;
        particle.opacity = 0.0;
    }
    particles[id] = particle;
}

vertex FileFragmentRaster fileMeshVertex(
    constant FrameUniforms &frame [[buffer(0)]],
    constant FileAbsorptionUniforms &event [[buffer(1)]],
    uint vertexID [[vertex_id]]
) {
    const uint cellsPerAxis = 15u;
    const uint verticesPerCell = 6u;
    const uint verticesPerItem =
        cellsPerAxis * cellsPerAxis * verticesPerCell;
    uint item = min(
        vertexID / verticesPerItem,
        max(event.itemCount, 1u) - 1u
    );
    uint itemVertex = vertexID % verticesPerItem;
    uint cell = itemVertex / verticesPerCell;
    uint cornerID = itemVertex % verticesPerCell;
    const float2 corners[6] = {
        float2(0,0), float2(1,0), float2(0,1),
        float2(0,1), float2(1,0), float2(1,1)
    };
    float2 grid = float2(
        float(cell % cellsPerAxis),
        float(cell / cellsPerAxis)
    );
    float2 iconUV = (grid + corners[cornerID]) / float(cellsPerAxis);
    float progress = saturate(event.progress);
    float2 initialOffset = (iconUV - 0.5) *
        float2(
            64.0 / max(frame.resolution.x, 1.0),
            64.0 / max(frame.resolution.y, 1.0)
        );
    float2 base = event.sourcePosition +
        event.inheritedVelocity * progress * 0.42;
    float2 toCentre = frame.blackHoleCenter - base;
    float distance = max(length(toCentre), 1e-5);
    float2 radial = toCentre / distance;
    float2 tangent = float2(-radial.y, radial.x);
    float radialComponent = dot(initialOffset, radial);
    float tangentComponent = dot(initialOffset, tangent);
    float tidal = smoothstep(0.08, 0.48, progress) *
        max(event.tidalStrength, 0.0) /
        max(distance * distance * 180.0, 0.45);
    float2 deformed = radial * radialComponent * (1.0 + tidal * 2.6) +
        tangent * tangentComponent / (1.0 + tidal * 1.2);
    float gravityProgress = progress * progress *
        max(event.captureStrength, 0.0);
    float2 center = base + radial *
        min(gravityProgress * 0.032 / max(distance, 0.035), distance * 0.68);
    center += deformed;

    FileFragmentRaster out;
    out.position = float4(
        center.x * 2.0 - 1.0,
        1.0 - center.y * 2.0,
        0,
        1
    );
    out.iconUV = iconUV;
    out.redshift = 0.0;
    out.opacity = 1.0 - smoothstep(0.30, 0.52, progress);
    out.debugValue = float4(
        saturate(0.0025 / (distance * distance)),
        saturate(abs(dot(event.inheritedVelocity, tangent)) * distance * 4.0),
        saturate(tidal * 0.7),
        smoothstep(0.30, 0.52, progress)
    );
    out.debugMode = event.debugMode;
    out.slice = item;
    return out;
}

vertex FileFragmentRaster fileFragmentVertex(
    constant FrameUniforms &frame [[buffer(0)]],
    constant FileAbsorptionUniforms &event [[buffer(1)]],
    const device AbsorptionParticle *particles [[buffer(2)]],
    uint vertexID [[vertex_id]]
) {
    const uint verticesPerFragment = 6u;
    uint fragmentID = vertexID / verticesPerFragment;
    uint cornerID = vertexID % verticesPerFragment;
    uint fragments = max(event.fragmentsPerItem, 1u);
    uint item = min(fragmentID / fragments, max(event.itemCount, 1u) - 1u);
    const float2 corners[6] = {
        float2(-1,-1), float2(1,-1), float2(-1,1),
        float2(-1,1), float2(1,-1), float2(1,1)
    };
    float2 corner = corners[cornerID];
    AbsorptionParticle particle = particles[fragmentID];
    float progress = saturate(event.progress);
    float2 center = particle.position;
    float distance = max(length(center - frame.blackHoleCenter), 1e-5);
    float2 radial = (center - frame.blackHoleCenter) / distance;
    float2 tangent = float2(-radial.y, radial.x);
    float tidal = saturate(
        event.tidalStrength * 0.0018 / max(distance * distance, 0.00018)
    );
    float breakupStart = mix(
        0.58,
        0.28,
        saturate(event.fragmentationAmount * 0.5)
    );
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
    uint rows = max((fragments + columns - 1u) / columns, 1u);
    float2 halfCell = 0.5 / float2(float(columns), float(rows));
    float2 iconUV = particle.sourceUV + corner * halfCell;
    float coherence = smoothstep(
        breakupStart,
        0.74,
        progress + length(particle.sourceUV - 0.5) * 0.08
    );

    FileFragmentRaster out;
    out.position = float4(center.x * 2.0 - 1.0, 1.0 - center.y * 2.0, 0, 1);
    out.iconUV = iconUV;
    out.redshift = particle.redshift;
    out.opacity = smoothstep(0.28, 0.48, progress) *
        particle.opacity * (1.0 - smoothstep(0.96, 1.0, progress));
    out.debugValue = float4(
        saturate(0.0025 / (distance * distance)),
        saturate(abs(particle.angularMomentum) * 4.0),
        saturate(tidal * 0.7),
        coherence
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

vertex FileTrailRaster fileTrailVertex(
    constant FrameUniforms &frame [[buffer(0)]],
    constant FileAbsorptionUniforms &event [[buffer(1)]],
    const device AbsorptionParticle *particles [[buffer(2)]],
    uint vertexID [[vertex_id]]
) {
    const float2 corners[6] = {
        float2(0,-1), float2(1,-1), float2(0,1),
        float2(0,1), float2(1,-1), float2(1,1)
    };
    uint particleID = vertexID / 6u;
    float2 corner = corners[vertexID % 6u];
    uint largeCount = event.itemCount * event.fragmentsPerItem;
    AbsorptionParticle particle = particles[largeCount + particleID];
    float speed = length(particle.velocity);
    float2 forward = speed > 1e-6
        ? particle.velocity / speed : float2(1.0, 0.0);
    float2 normal = float2(-forward.y, forward.x);
    float2 pixelScale = 1.0 / max(frame.resolution, float2(1.0));
    float2 position = particle.position -
        forward * corner.x * particle.trailLength * pixelScale +
        normal * corner.y * max(particle.size * 0.32, 0.45) * pixelScale;
    float p = saturate((event.progress - 0.38) / 0.62);

    FileTrailRaster out;
    out.position = float4(
        position.x * 2.0 - 1.0,
        1.0 - position.y * 2.0,
        0,
        1
    );
    out.sourceUV = particle.sourceUV;
    out.redshift = particle.redshift;
    out.opacity = smoothstep(0.0, 0.12, p) * particle.opacity *
        (1.0 - corner.x) * 0.54;
    out.slice = particleID % max(event.itemCount, 1u);
    return out;
}

fragment half4 fileTrailFragment(
    FileTrailRaster in [[stage_in]],
    texture2d_array<half> iconTexture [[texture(0)]]
) {
    constexpr sampler iconSampler(
        coord::normalized, address::clamp_to_edge, filter::linear
    );
    float3 colour = float3(
        iconTexture.sample(iconSampler, in.sourceUV, in.slice).rgb
    );
    colour = mix(colour, float3(0.58, 0.025, 0.004), in.redshift);
    return half4(half3(colour * in.opacity), half(in.opacity));
}

vertex FileDustRaster fileDustVertex(
    constant FrameUniforms &frame [[buffer(0)]],
    constant FileAbsorptionUniforms &event [[buffer(1)]],
    const device AbsorptionParticle *particles [[buffer(2)]],
    uint id [[vertex_id]]
) {
    uint largeCount = event.itemCount * event.fragmentsPerItem;
    AbsorptionParticle particle = particles[largeCount + id];
    float p = saturate((event.progress - 0.34) / 0.66);
    float2 center = particle.position;
    FileDustRaster out;
    out.position = float4(center.x * 2.0 - 1.0, 1.0 - center.y * 2.0, 0, 1);
    out.pointSize = event.reduceMotion != 0 ? 0.0 : particle.size;
    out.redshift = particle.redshift;
    out.opacity = smoothstep(0.0, 0.12, p) * particle.opacity *
        (1.0 - smoothstep(0.96, 1.0, event.progress));
    out.sourceUV = particle.sourceUV;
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
    float3 iconColour = float3(
        iconTexture.sample(iconSampler, in.sourceUV, in.slice).rgb
    );
    float3 base = mix(
        iconColour,
        float3(0.95, 0.56, 0.18),
        0.12
    );
    float3 shifted = mix(base, float3(0.62, 0.03, 0.005), in.redshift);
    if (in.debugMode == 16u) {
        shifted = mix(float3(0.05, 0.3, 1.0), float3(1.0, 0.05, 0.02), in.speed);
    }
    return half4(half3(shifted * alpha), half(alpha));
}
