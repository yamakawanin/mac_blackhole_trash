/*
 Ported and adapted from ghostty-blackhole/blackhole.glsl.
 Copyright (c) 2026 s13k <s13k@pm.me>
 Licensed under the MIT License; see THIRD_PARTY_NOTICES.md.

 This is ported/adapted code, not an entirely original renderer. The original
 Schwarzschild null-geodesic integration, finite-camera weak-lensing fit,
 multi-crossing disk model, blackbody approximation, relativistic shift and
 beaming, procedural streaks/stars, dilation, and tone mapping are retained.
*/
#include "SharedTypes.h"

constant float kCriticalImpact = 2.5980762;
constant float kPi = 3.14159265359;
constant uint kMaximumGeodesicSteps = 96;

static float bhHash21(float2 p) {
    p = fract(p * float2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

static float bhWrappedNoise(float2 p, float periodY) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float period = max(periodY, 1.0);
    float y0 = fmod(fmod(i.y, period) + period, period);
    float y1 = fmod(fmod(i.y + 1.0, period) + period, period);
    return mix(
        mix(bhHash21(float2(i.x, y0)), bhHash21(float2(i.x + 1.0, y0)), f.x),
        mix(bhHash21(float2(i.x, y1)), bhHash21(float2(i.x + 1.0, y1)), f.x),
        f.y
    );
}

static float2 bhMirrorUV(float2 u) {
    return 1.0 - abs(1.0 - fmod(fmod(u, 2.0) + 2.0, 2.0));
}

static float2 bhRotate(float2 v, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * v.x - s * v.y, s * v.x + c * v.y);
}

static float3 bhSafeNormalize(float3 value) {
    return value * rsqrt(max(dot(value, value), 1e-10));
}

static float3 bhBlackbody(float temperature) {
    float t = clamp(temperature, 1500.0, 40000.0) / 100.0;
    float r = t <= 66.0 ? 1.0 : clamp(1.292936 * pow(t - 60.0, -0.1332047), 0.0, 1.0);
    float g = t <= 66.0
        ? clamp(0.3900816 * log(max(t, 1e-5)) - 0.6318414, 0.0, 1.0)
        : clamp(1.1298909 * pow(t - 60.0, -0.0755148), 0.0, 1.0);
    float b = t >= 66.0 ? 1.0
        : (t <= 19.0 ? 0.0
           : clamp(0.5432068 * log(max(t - 10.0, 1e-5)) - 1.1962540, 0.0, 1.0));
    return float3(r, g, b);
}

static float bhInfluenceFalloff(float radius, float support) {
    // Quintic smoothstep has zero slope at both ends and reaches exact zero,
    // preventing an observable circular boundary.
    float x = saturate(1.0 - radius / max(support, 1e-4));
    return x * x * x * (x * (x * 6.0 - 15.0) + 10.0);
}

static float3 bhAcceleration(float3 x, float h2) {
    float r2 = max(dot(x, x), 1e-8);
    return -1.5 * h2 * x / max(r2 * r2 * sqrt(r2), 1e-8);
}

struct BHTraceResult {
    float3 x;
    float3 direction;
    float3 emission;
    float transmittance;
    float minimumRadius;
    float accumulatedAngle;
    float travelDistance;
    uint stepCount;
    bool captured;
};

static void bhAccumulateDiskCrossing(
    float3 previous,
    float3 current,
    float previousSide,
    float currentSide,
    float3 diskNormal,
    float3 diskAxis,
    float3 rayDirection,
    constant FrameUniforms &frame,
    constant ShaderRenderSettings &settings,
    thread float3 &emission,
    thread float &transmittance
) {
    float crossingT = previousSide / max(previousSide - currentSide, 1e-6);
    float3 crossing = mix(previous, current, saturate(crossingT));
    float radius = length(crossing);
    float inner = max(settings.diskInner, 1.6);
    float outer = max(settings.diskOuter, inner + 0.5);
    if (!(radius > inner && radius < outer)) return;

    float band = smoothstep(inner, inner * 1.25, radius) *
                 (1.0 - smoothstep(outer * 0.70, outer, radius));
    float phi = atan2(dot(crossing, diskAxis), crossing.x);
    float turns = phi / (2.0 * kPi);
    float kepler = pow(inner / max(radius, 1e-4), 1.5);
    float localDilation = sqrt(max(1.0 - 1.5 / radius, 0.02));
    float globalDilation = mix(1.0, 0.2, frame.normalizedTrashMass);
    float directionSign = settings.diskSpeed < 0.0 ? -1.0 : 1.0;
    float swirl = radius * settings.diskWinding * 0.12 -
        frame.time * kepler * abs(settings.diskSpeed) *
        localDilation * globalDilation * directionSign;
    float streaks =
        bhWrappedNoise(float2(radius * 2.8, turns * 19.0 + swirl * 3.0), 19.0) * 0.65 +
        bhWrappedNoise(float2(radius, turns * 9.0 + swirl * 1.5 + 7.0), 9.0) * 0.35;
    streaks = 0.35 + settings.diskContrast * streaks * streaks;

    float3 gasDirection = bhSafeNormalize(cross(diskNormal, crossing)) * directionSign;
    float beta = clamp(rsqrt(max(2.0 * (radius - 1.0), 0.2)), 0.0, 0.99);
    float shift = localDilation /
        max(1.0 + beta * dot(gasDirection, bhSafeNormalize(rayDirection)), 0.05);
    shift = mix(1.0, shift, settings.dopplerMix);

    float profileBase = max(1.0 - sqrt(inner / radius), 0.0);
    float temperatureProfile =
        pow(inner / radius, 0.75) * pow(profileBase, 0.25) / 0.488;
    float3 blackbody = bhBlackbody(settings.diskTemperature * temperatureProfile * shift);
    float boost = pow(max(shift, 0.001), settings.beamingExponent);
    float density = band * streaks;
    emission += transmittance * blackbody *
        (settings.diskEmission * 2.2 * density * temperatureProfile *
         temperatureProfile * boost);
    transmittance *= 1.0 - clamp(settings.diskOpacity * density, 0.0, 1.0);
}

static BHTraceResult bhTraceGeodesic(
    float2 impact,
    float cameraZ,
    constant FrameUniforms &frame,
    constant ShaderRenderSettings &settings
) {
    float3 x = float3(impact, cameraZ);
    float3 v = float3(0.0, 0.0, -1.0);
    float h2 = dot(impact, impact);
    float ci = cos(settings.diskInclination), si = sin(settings.diskInclination);
    float3 diskNormal = float3(0.0, si, ci);
    float3 diskAxis = float3(0.0, ci, -si);
    float3 emission = 0.0;
    float transmittance = 1.0;
    bool captured = false;
    float minimumRadius = length(x);
    float accumulatedAngle = 0.0;
    float travelDistance = 0.0;
    uint stepCount = 0;
    float previousSide = dot(x, diskNormal);
    float3 previous = x;
    uint limit = min(settings.geodesicSteps, kMaximumGeodesicSteps);

    for (uint step = 0; step < kMaximumGeodesicSteps; ++step) {
        if (step >= limit) break;
        float r2 = dot(x, x);
        if (!isfinite(r2) || r2 < 1.0) { captured = true; break; }
        if (x.z < -cameraZ && v.z < 0.0) break;
        if (r2 > 4.0 * cameraZ * cameraZ) break;
        float radius = sqrt(max(r2, 1e-8));
        minimumRadius = min(minimumRadius, radius);
        float dt = clamp(0.16 * radius, 0.03, 1.5);
        v += bhAcceleration(x, h2) * (0.5 * dt);
        x += v * dt;
        v += bhAcceleration(x, h2) * (0.5 * dt);
        if (!all(isfinite(x)) || !all(isfinite(v))) { captured = true; break; }
        float3 segment = x - previous;
        travelDistance += length(segment);
        float previousPhi = atan2(previous.y, previous.x);
        float currentPhi = atan2(x.y, x.x);
        float deltaPhi = currentPhi - previousPhi;
        if (deltaPhi > kPi) deltaPhi -= 2.0 * kPi;
        if (deltaPhi < -kPi) deltaPhi += 2.0 * kPi;
        accumulatedAngle += abs(deltaPhi);
        stepCount = step + 1;

        float side = dot(x, diskNormal);
        if (side * previousSide < 0.0 && transmittance > 0.02) {
            bhAccumulateDiskCrossing(
                previous, x, previousSide, side, diskNormal, diskAxis, v,
                frame, settings, emission, transmittance
            );
        }
        previousSide = side;
        previous = x;
    }
    if (!captured && dot(x, x) < 4.0) captured = true;
    return BHTraceResult{
        x, bhSafeNormalize(v), emission, transmittance,
        minimumRadius, accumulatedAngle, travelDistance, stepCount, captured
    };
}

static float4 bhSampleOpticalCursor(
    float2 sourceUV,
    float2 displayUV,
    float travelDelay,
    float pathOrder,
    constant FrameUniforms &frame,
    constant CursorDelaySample *cursorSamples,
    constant CursorOpticsUniforms &cursorOptics,
    texture2d<half> cursorTexture
) {
    if (cursorOptics.enabled == 0 || cursorOptics.sampleCount == 0 ||
        any(sourceUV < 0.0) || any(sourceUV > 1.0)) {
        return 0.0;
    }
    float normalizedDelay = saturate(
        travelDelay / max(cursorOptics.maximumDelay, 1e-4)
    );
    uint index = min(
        uint(round(normalizedDelay * float(cursorOptics.sampleCount - 1))),
        cursorOptics.sampleCount - 1
    );
    float4 delayed = cursorSamples[index].positionAndVisibility;
    if (delayed.w <= 0.0) return 0.0;
    float directDistance = length(
        (displayUV - cursorOptics.directCursorPosition) * frame.resolution
    );
    float historicalMarkerDistance = length(
        (displayUV - delayed.xy) * frame.resolution
    );
    if (cursorOptics.debugMode == 1u) {
        if (directDistance < 5.0) return float4(1.0, 0.0, 0.0, 1.0);
        if (historicalMarkerDistance < 5.0) return float4(0.0, 1.0, 0.0, 1.0);
    }
    if (cursorOptics.debugMode == 2u && historicalMarkerDistance < 6.0) {
        return float4(0.0, 1.0, 0.0, 1.0);
    }
    if (directDistance < cursorOptics.directSuppressionRadiusPixels) {
        if (cursorOptics.debugMode == 6u) {
            return float4(1.0, 0.8, 0.0, 0.72);
        }
        return 0.0;
    }

    float2 cursorSizeUV = cursorOptics.textureSizePixels /
        max(frame.resolution, float2(1.0));
    float2 cursorOrigin = delayed.xy -
        cursorOptics.hotspotPixels / max(frame.resolution, float2(1.0));
    float2 cursorUV = (sourceUV - cursorOrigin) /
        max(cursorSizeUV, float2(1e-5));
    if (any(cursorUV < 0.0) || any(cursorUV > 1.0)) return 0.0;

    constexpr sampler cursorSampler(
        coord::normalized,
        address::clamp_to_zero,
        filter::linear
    );
    float4 cursor = float4(cursorTexture.sample(cursorSampler, cursorUV));
    float orderAttenuation = exp(-0.82 * max(pathOrder, 0.0));
    float delayAttenuation = exp(-0.32 * normalizedDelay);
    cursor.a *= cursorOptics.intensity * orderAttenuation * delayAttenuation;
    cursor.rgb *= cursorOptics.intensity * orderAttenuation * delayAttenuation;
    if (cursor.a > 0.001) {
        if (cursorOptics.debugMode == 3u ||
            cursorOptics.debugMode == 7u) {
            cursor.rgb = mix(
                float3(0.0, 0.35, 1.0),
                float3(1.0, 0.05, 0.0),
                normalizedDelay
            ) * cursor.a;
        } else if (cursorOptics.debugMode == 4u ||
                   cursorOptics.debugMode == 8u) {
            float orderBand = saturate(pathOrder / 3.0);
            cursor.rgb = mix(
                float3(0.1, 1.0, 0.25),
                float3(0.8, 0.05, 1.0),
                orderBand
            ) * cursor.a;
        } else if (cursorOptics.debugMode == 5u) {
            cursor.rgb = float3(cursor.a);
        } else if (cursorOptics.debugMode == 9u) {
            cursor.rgb = (pathOrder < 0.5
                ? float3(0.1, 0.8, 1.0)
                : float3(1.0, 0.3, 0.05)) * cursor.a;
        } else if (cursorOptics.debugMode == 10u) {
            cursor.rgb = float3(
                saturate(delayed.x),
                saturate(delayed.y),
                0.2
            ) * cursor.a;
        }
    }
    return cursor;
}

fragment half4 blackHoleFragment(
    RasterData in [[stage_in]],
    constant FrameUniforms &frame [[buffer(0)]],
    constant ShaderRenderSettings &settings [[buffer(1)]],
    constant CursorDelaySample *cursorSamples [[buffer(2)]],
    constant CursorOpticsUniforms &cursorOptics [[buffer(3)]],
    texture2d<half> unifiedSceneTexture [[texture(0)]],
    texture2d<half> cursorTexture [[texture(1)]]
) {
    constexpr sampler sceneSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    const float2 jitterPattern[4] = {
        float2(-0.25, -0.25), float2(0.25, -0.25),
        float2(-0.25, 0.25), float2(0.25, 0.25)
    };
    float2 uv = in.uv + jitterPattern[frame.frameIndex & 3] /
        max(frame.resolution, float2(1.0));
    float aspect = frame.resolution.x / max(frame.resolution.y, 1.0);
    float2 center = frame.blackHoleCenter;
    float2 p = (uv - center) * float2(aspect, 1.0);
    float screenRadius = length(p);

    float massScale = mix(0.68, 1.42, frame.normalizedTrashMass);
    if (frame.collapseProgress > 0.0) {
        massScale *= mix(1.0, 0.18, smoothstep(0.2, 1.0, frame.collapseProgress));
    }
    float shadowRadius = max(settings.holeRadius * massScale, 0.025);
    float support = shadowRadius * max(7.0, settings.diskOuter * 1.15);
    float influence = bhInfluenceFalloff(screenRadius, support);
    if (influence <= 0.0) return half4(0.0);

    float worldScale = kCriticalImpact / max(shadowRadius, 1e-4);
    float2 impact = bhRotate(float2(p.x, -p.y), settings.diskRoll) * worldScale;
    float b = length(impact);
    float diskOuter = max(settings.diskOuter, settings.diskInner + 0.5);
    float bmax = diskOuter + 3.0;
    float cameraZ = max(14.0, diskOuter + 5.0);
    if (b >= bmax) {
        float u = cameraZ * rsqrt(max(cameraZ * cameraZ + b * b, 1e-6));
        float deflection =
            (2.0 / max(worldScale * worldScale, 1e-6)) / max(screenRadius, 1e-4) *
            (1.29 * u + 0.07) * max(settings.lensDepth - 2.14 * u + 0.75, 0.0) *
            influence;
        float2 direction = p / max(screenRadius, 1e-5);
        float aberration = 0.035 * smoothstep(1.0, 2.0, b / bmax);
        float3 lensed = 0.0;
        float alpha = 0.0;
        for (uint channel = 0; channel < 3; ++channel) {
            float k = 1.0 + (float(channel) - 1.0) * aberration;
            float2 displaced = p - direction * deflection * k;
            float2 sampleUV = bhMirrorUV(center + displaced / float2(aspect, 1.0));
            float4 sampleValue = float4(unifiedSceneTexture.sample(sceneSampler, sampleUV));
            lensed[channel] = sampleValue[channel];
            alpha = max(alpha, sampleValue.a);
        }
        float2 cursorSampleUV = center +
            (p - direction * deflection) / float2(aspect, 1.0);
        float4 opticalCursor = bhSampleOpticalCursor(
            cursorSampleUV, uv, deflection * 0.35, 0.0,
            frame, cursorSamples, cursorOptics, cursorTexture
        );
        float3 colour = lensed * alpha;
        colour = colour * (1.0 - opticalCursor.a) + opticalCursor.rgb;
        alpha = max(alpha, opticalCursor.a);
        return half4(half3(colour), half(alpha));
    }

    BHTraceResult trace = bhTraceGeodesic(impact, cameraZ, frame, settings);
    float3 background = 0.0;
    float backgroundAlpha = 0.0;
    float2 sourceUV = float2(-10.0);
    if (!trace.captured) {
        float3 direction = trace.direction;
        if (direction.z < -0.05) {
            float projectionT = (-settings.lensDepth - trace.x.z) /
                                min(direction.z, -0.05);
            float3 hit = trace.x + direction * projectionT;
            float2 q = bhRotate(hit.xy, -settings.diskRoll) / worldScale;
            float2 displaced = float2(q.x, -q.y);
            float2 sampleUV = bhMirrorUV(
                center + (p + (displaced - p) * influence) / float2(aspect, 1.0)
            );
            sourceUV = center +
                (p + (displaced - p) * influence) / float2(aspect, 1.0);
            float4 sampled = float4(unifiedSceneTexture.sample(sceneSampler, sampleUV));
            float toward = smoothstep(0.05, 0.35, -direction.z);
            background = sampled.rgb * toward;
            backgroundAlpha = sampled.a * toward;
        }
    }

    float massEmission = mix(0.72, 1.38, frame.normalizedTrashMass);
    float3 disk = 1.0 - exp(
        -trace.emission * settings.exposure * massEmission
    );
    float photonProximity = exp(-pow((b - kCriticalImpact) / 0.10, 2.0));
    float pulse = frame.consumptionProgress >= 0.0
        ? exp(-pow((frame.consumptionProgress - 0.94) / 0.08, 2.0)) : 0.0;
    disk += float3(1.0, 0.38, 0.08) * photonProximity *
            settings.bloomIntensity *
            mix(0.08, 0.22, frame.normalizedTrashMass) *
            (1.0 + pulse * 1.8);
    float3 colour = background * trace.transmittance + disk;
    float alpha = saturate(max(backgroundAlpha * trace.transmittance,
                              max(colour.x, max(colour.y, colour.z))));
    if (!trace.captured) {
        float excessDistance = max(trace.travelDistance - 2.0 * cameraZ, 0.0);
        float pathOrder = floor(trace.accumulatedAngle / kPi);
        float travelDelay = excessDistance * 0.025 + pathOrder * 0.12;
        float4 opticalCursor = bhSampleOpticalCursor(
            sourceUV, uv, travelDelay, pathOrder,
            frame, cursorSamples, cursorOptics, cursorTexture
        );
        colour = colour * (1.0 - opticalCursor.a) + opticalCursor.rgb;
        alpha = max(alpha, opticalCursor.a);
    }
    if (trace.captured && all(trace.emission < float3(1e-5))) {
        // Event horizon occludes every unified-scene element.
        colour = 0.0;
        alpha = saturate(influence * smoothstep(kCriticalImpact + 0.15,
                                               kCriticalImpact - 0.1, b));
    }
    colour = max(colour, 0.0);
    return half4(half3(colour * alpha), half(alpha));
}
