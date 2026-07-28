/*
 Newly implemented Hawking-radiation particle system for BlackHole Trash.
 Copyright (c) 2026 s13k <s13k@pm.me>
 Licensed under the MIT License; see THIRD_PARTY_NOTICES.md.
*/
#include "SharedTypes.h"

struct Particle {
    float2 position;
    float2 velocity;
    float age;
    float lifetime;
    float size;
    float temperature;
};

struct ParticleRaster {
    float4 position [[position]];
    float pointSize [[point_size]];
    float ageRatio;
    float temperature;
    float trailAlpha;
};

static float particleHash(uint value) {
    value ^= value >> 16;
    value *= 0x7feb352d;
    value ^= value >> 15;
    value *= 0x846ca68b;
    value ^= value >> 16;
    return float(value & 0x00ffffff) / float(0x01000000);
}

kernel void particleUpdateKernel(
    device Particle *particles [[buffer(0)]],
    constant FrameUniforms &frame [[buffer(1)]],
    uint id [[thread_position_in_grid]]
) {
    if (id >= 2048 || id >= frame.padding) return;
    Particle p = particles[id];
    bool burst = frame.particleBurst > 0.001;
    if (p.age >= p.lifetime || p.lifetime <= 0.0) {
        if (!burst) {
            p.age = 2.0;
            p.lifetime = 1.0;
            particles[id] = p;
            return;
        }
        float angle = particleHash(id * 17 + frame.frameIndex) * 6.2831853;
        float speed = mix(0.12, 0.48, particleHash(id * 31 + 9)) *
            frame.particleBurst;
        p.position = frame.blackHoleCenter;
        p.velocity = float2(cos(angle), sin(angle)) * speed;
        p.age = 0.0;
        p.lifetime = mix(0.45, 1.35, particleHash(id * 47 + 3));
        p.size = mix(1.2, 4.5, particleHash(id * 71 + 5));
        p.temperature = mix(3500.0, 16000.0, particleHash(id * 97 + 11));
    } else {
        float2 d = p.position - frame.blackHoleCenter;
        float turbulence = sin((d.yx + frame.time) * float2(31.0, 27.0)).x;
        p.velocity += float2(-d.y, d.x) * turbulence * 0.08 * frame.deltaTime;
        p.position += p.velocity * frame.deltaTime;
        p.age += frame.deltaTime;
    }
    particles[id] = p;
}

vertex ParticleRaster particleVertex(
    const device Particle *particles [[buffer(0)]],
    constant FrameUniforms &frame [[buffer(1)]],
    constant ShaderRenderSettings &settings [[buffer(2)]],
    uint id [[vertex_id]]
) {
    uint particleID = id >> 1;
    bool isTrail = (id & 1u) != 0u;
    Particle p = particles[particleID];
    float2 renderPosition = p.position;
    if (isTrail) {
        renderPosition -= p.velocity * 0.055;
    }
    ParticleRaster out;
    out.position = float4(
        renderPosition.x * 2.0 - 1.0,
        1.0 - renderPosition.y * 2.0,
        0.0,
        1.0
    );
    out.pointSize = p.age < p.lifetime
        ? p.size * (isTrail ? 0.62 : 1.0) : 0.0;
    // This pass is composited after the geodesic pass, so it must explicitly
    // respect the event horizon. Particles are born at the centre but remain
    // invisible until they have cleared the pure-black shadow.
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 horizonDelta =
        (renderPosition - frame.blackHoleCenter) * float2(aspect, 1.0);
    float massScale = blackHoleVisualMassScale(
        frame.normalizedTrashMass,
        frame.collapseProgress
    );
    float shadowRadius = max(settings.holeRadius * massScale, 0.003);
    float horizonVisibility = smoothstep(
        shadowRadius * 1.08,
        shadowRadius * 1.34,
        length(horizonDelta)
    );
    out.pointSize *= horizonVisibility;
    if (isTrail && frame.reduceMotion != 0) out.pointSize = 0.0;
    out.ageRatio = saturate(p.age / max(p.lifetime, 1e-4));
    out.temperature = p.temperature;
    out.trailAlpha = isTrail ? 0.24 : 1.0;
    return out;
}

fragment half4 particleFragment(
    ParticleRaster in [[stage_in]],
    float2 point [[point_coord]]
) {
    float radius = length(point - 0.5) * 2.0;
    float alpha = (1.0 - smoothstep(0.35, 1.0, radius)) *
                  (1.0 - smoothstep(0.55, 1.0, in.ageRatio)) *
                  in.trailAlpha;
    float hot = saturate((in.temperature - 3500.0) / 12500.0);
    float3 colour = mix(float3(1.0, 0.28, 0.04), float3(0.55, 0.78, 1.0), hot);
    return half4(half3(colour * alpha), half(alpha));
}
