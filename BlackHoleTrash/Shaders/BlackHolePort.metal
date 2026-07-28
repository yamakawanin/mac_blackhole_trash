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

constant float kHorizonRadius = 2.0;
constant float kPhotonSphereRadius = 3.0;
constant float kCriticalImpact = 5.1961524;
constant float kPi = 3.14159265359;
constant float kHorizonEpsilon = 1e-3;
constant uint kMaximumGeodesicSteps = 512;

enum BHGeodesicStatus : uint {
    BHGeodesicInvalid = 0,
    BHGeodesicBackgroundHit = 1,
    BHGeodesicCaptured = 2,
    BHGeodesicEscaped = 3,
    BHGeodesicReturningForegroundHit = 4,
    BHGeodesicMaximumSteps = 5
};

enum BHGeodesicFlags : uint {
    BHPassedPeriapsis = 1u << 0,
    BHHitBackgroundPlane = 1u << 1,
    BHHitReturningForegroundPlane = 1u << 2,
    BHNearPhotonSphere = 1u << 3
};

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

static float2 bhOrbitDerivative(float2 state) {
    // Canonical Schwarzschild null orbit in G = c = M = 1:
    // u' = q, q' = -u + 3u².
    return float2(state.y, -state.x + 3.0 * state.x * state.x);
}

static float2 bhRK4Step(float2 state, float h) {
    float2 k1 = bhOrbitDerivative(state);
    float2 k2 = bhOrbitDerivative(state + 0.5 * h * k1);
    float2 k3 = bhOrbitDerivative(state + 0.5 * h * k2);
    float2 k4 = bhOrbitDerivative(state + h * k3);
    return state + (h / 6.0) * (k1 + 2.0 * k2 + 2.0 * k3 + k4);
}

struct BHTraceResult {
    float3 position;
    float3 direction;
    float3 backgroundHit;
    float3 foregroundHit;
    float3 emission;
    float transmittance;
    float impactParameter;
    float minimumRadius;
    float accumulatedAngle;
    float geodesicTravelTime;
    float excessTravelTime;
    float displacementPixels;
    uint stepCount;
    uint orbitCount;
    uint status;
    uint flags;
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
    float3 diskBasis = bhSafeNormalize(cross(diskAxis, diskNormal));
    float phi = atan2(
        dot(crossing, diskAxis),
        dot(crossing, diskBasis)
    );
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
    float backgroundDistance,
    float foregroundDistance,
    constant FrameUniforms &frame,
    constant ShaderRenderSettings &settings
) {
    float3 observer = float3(0.0, 0.0, cameraZ);
    float3 rayDirection = bhSafeNormalize(float3(impact, -cameraZ));
    float3 radialBasis = float3(0.0, 0.0, 1.0);
    float3 normalCandidate = cross(radialBasis, rayDirection);
    float normalLengthSquared = dot(normalCandidate, normalCandidate);
    float3 orbitalNormal = normalLengthSquared > 1e-10
        ? normalCandidate * rsqrt(normalLengthSquared)
        : float3(0.0, 1.0, 0.0);
    float3 tangentialBasis = bhSafeNormalize(cross(orbitalNormal, radialBasis));
    if (dot(tangentialBasis, rayDirection) < 0.0) {
        tangentialBasis = -tangentialBasis;
    }

    float inwardCosine = saturate(dot(rayDirection, -radialBasis));
    float sinPsi = sqrt(max(1.0 - inwardCosine * inwardCosine, 0.0));
    float observerLapse = sqrt(max(1.0 - 2.0 / cameraZ, 1e-6));
    float impactParameter = cameraZ * sinPsi / observerLapse;
    if (!isfinite(impactParameter) || impactParameter < 1e-5) {
        impactParameter = 1e-5;
    }

    float u = 1.0 / cameraZ;
    float firstIntegral = 1.0 / (impactParameter * impactParameter) -
        u * u + 2.0 * u * u * u;
    float q = sqrt(max(firstIntegral, 0.0));
    float phi = 0.0;
    float3 x = observer;
    float3 previous = x;
    float3 direction = rayDirection;
    float3 backgroundHit = float3(0.0);
    float3 foregroundHit = float3(0.0);
    float tilt = settings.diskTiltRadians +
        settings.nutationRadians * sin(frame.time * 0.17 + 0.8);
    float precession = settings.precessionEnabled != 0
        ? frame.time * (2.0 * kPi / 60.0) *
            max(settings.precessionSpeed, 0.0)
        : 0.0;
    float3 diskNormal = bhSafeNormalize(float3(
        sin(tilt) * cos(precession),
        cos(tilt),
        sin(tilt) * sin(precession)
    ));
    float3 referenceAxis = abs(diskNormal.z) < 0.92
        ? float3(0.0, 0.0, 1.0)
        : float3(1.0, 0.0, 0.0);
    float3 diskAxis = bhSafeNormalize(cross(diskNormal, referenceAxis));
    float3 emission = 0.0;
    float transmittance = 1.0;
    float minimumRadius = cameraZ;
    float accumulatedAngle = 0.0;
    float travelTime = 0.0;
    uint stepCount = 0;
    float previousSide = dot(x, diskNormal);
    uint status = BHGeodesicMaximumSteps;
    uint flags = 0u;
    bool passedPeriapsis = false;
    float previousQ = q;
    uint limit = min(settings.geodesicSteps, kMaximumGeodesicSteps);

    for (uint step = 0; step < kMaximumGeodesicSteps; ++step) {
        if (step >= limit) break;
        if (!isfinite(u) || !isfinite(q) || u <= 0.0) {
            status = passedPeriapsis ? BHGeodesicEscaped : BHGeodesicInvalid;
            break;
        }
        float radius = 1.0 / u;
        minimumRadius = min(minimumRadius, radius);
        if (radius <= kHorizonRadius * (1.0 + kHorizonEpsilon)) {
            status = BHGeodesicCaptured;
            break;
        }
        if (abs(radius - kPhotonSphereRadius) < 0.35) {
            flags |= BHNearPhotonSphere;
        }

        float criticality = abs(impactParameter - kCriticalImpact) /
            kCriticalImpact;
        float h = 0.075;
        h = mix(h, 0.032, 1.0 - smoothstep(0.0, 0.12, criticality));
        h = min(h, mix(0.022, 0.050,
            smoothstep(kHorizonRadius, 5.5, radius)));

        float2 nextState = bhRK4Step(float2(u, q), h);
        previousQ = q;
        u = nextState.x;
        q = nextState.y;
        phi += h;
        accumulatedAngle += abs(h);
        if (!passedPeriapsis && previousQ > 0.0 && q <= 0.0) {
            passedPeriapsis = true;
            flags |= BHPassedPeriapsis;
        }
        if (!isfinite(u) || u <= 0.0) {
            status = passedPeriapsis ? BHGeodesicEscaped : BHGeodesicInvalid;
            break;
        }

        radius = 1.0 / u;
        x = radius * (
            cos(phi) * radialBasis + sin(phi) * tangentialBasis
        );
        if (!all(isfinite(x))) {
            status = BHGeodesicInvalid;
            break;
        }
        float3 segment = x - previous;
        direction = bhSafeNormalize(segment);
        float lapse = max(1.0 - 2.0 / max(radius, 2.001), 1e-4);
        travelTime += abs(radius * radius /
            (max(abs(impactParameter), 1e-5) * lapse) * h);
        stepCount = step + 1;

        float side = dot(x, diskNormal);
        if (side * previousSide < 0.0 && transmittance > 0.02) {
            bhAccumulateDiskCrossing(
                previous, x, previousSide, side, diskNormal, diskAxis, direction,
                frame, settings, emission, transmittance
            );
        }

        float backgroundPrevious = previous.z + backgroundDistance;
        float backgroundCurrent = x.z + backgroundDistance;
        if (backgroundPrevious * backgroundCurrent <= 0.0 &&
            abs(backgroundCurrent - backgroundPrevious) > 1e-6) {
            float interpolation = saturate(
                backgroundPrevious /
                (backgroundPrevious - backgroundCurrent)
            );
            backgroundHit = mix(previous, x, interpolation);
            flags |= BHHitBackgroundPlane;
            status = BHGeodesicBackgroundHit;
            break;
        }

        float foregroundPrevious = previous.z - foregroundDistance;
        float foregroundCurrent = x.z - foregroundDistance;
        if (passedPeriapsis &&
            direction.z > 0.0 &&
            accumulatedAngle >= kPi - 0.18 &&
            minimumRadius < kPhotonSphereRadius * 1.8 &&
            foregroundPrevious * foregroundCurrent <= 0.0 &&
            abs(foregroundCurrent - foregroundPrevious) > 1e-6) {
            float interpolation = saturate(
                foregroundPrevious /
                (foregroundPrevious - foregroundCurrent)
            );
            foregroundHit = mix(previous, x, interpolation);
            flags |= BHHitReturningForegroundPlane;
            status = BHGeodesicReturningForegroundHit;
            break;
        }

        if (passedPeriapsis && radius > cameraZ * 1.8 && q < 0.0) {
            status = BHGeodesicEscaped;
            break;
        }
        previousSide = side;
        previous = x;
    }

    float directTime = cameraZ + backgroundDistance;
    float excessTime = max(travelTime - directTime, 0.0);
    float displacement = status == BHGeodesicBackgroundHit
        ? length(backgroundHit.xy - impact) : 0.0;
    return BHTraceResult{
        x, direction, backgroundHit, foregroundHit, emission, transmittance,
        impactParameter, minimumRadius, accumulatedAngle, travelTime,
        excessTime, displacement, stepCount,
        uint(floor(accumulatedAngle / (2.0 * kPi))), status, flags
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

// Stable thin-lens cursor images complement the full geodesic source lookup.
// Very near alignment maps a tiny cursor source onto an Einstein ring; relying
// on a single discrete geodesic foreground hit can therefore miss every cursor
// texel. These two analytic image branches keep the observable cursor mirrors
// continuous while the desktop itself still uses the authoritative RK4 trace.
static float4 bhSampleThinLensCursor(
    float2 displayUV,
    float2 center,
    float aspect,
    float shadowRadius,
    constant FrameUniforms &frame,
    constant CursorDelaySample *cursorSamples,
    constant CursorOpticsUniforms &cursorOptics,
    texture2d<half> cursorTexture
) {
    if (cursorOptics.enabled == 0 || cursorOptics.sampleCount == 0) {
        return 0.0;
    }
    float4 sourceSample = cursorSamples[0].positionAndVisibility;
    if (sourceSample.w <= 0.0 || any(sourceSample.xy < 0.0) ||
        any(sourceSample.xy > 1.0)) {
        return 0.0;
    }
    float directDistance = length(
        (displayUV - cursorOptics.directCursorPosition) * frame.resolution
    );
    if (directDistance < cursorOptics.directSuppressionRadiusPixels) {
        return 0.0;
    }

    float2 betaVector =
        (sourceSample.xy - center) * float2(aspect, 1.0);
    float beta = length(betaVector);
    float2 radial = beta > 1e-5
        ? betaVector / beta
        : float2(1.0, 0.0);
    float einsteinRadius = max(shadowRadius * 1.42, 0.008);
    float discriminant = sqrt(beta * beta +
                              4.0 * einsteinRadius * einsteinRadius);
    float theta[2] = {
        0.5 * (beta + discriminant),
        0.5 * (beta - discriminant)
    };
    constexpr sampler cursorSampler(
        coord::normalized,
        address::clamp_to_zero,
        filter::linear
    );
    float4 result = 0.0;
    for (uint branch = 0; branch < 2; ++branch) {
        float2 imageUV = center +
            radial * theta[branch] / float2(aspect, 1.0);
        float2 deltaPixels = (displayUV - imageUV) * frame.resolution;
        float alignment = einsteinRadius /
            max(beta + einsteinRadius, 1e-4);
        float scale = mix(0.88, 1.9, alignment);
        // Opposite parity is the characteristic mirror image of the
        // secondary branch.
        if (branch == 1) {
            deltaPixels.x = -deltaPixels.x;
        }
        float2 cursorUV = (
            deltaPixels / scale + cursorOptics.hotspotPixels
        ) / max(cursorOptics.textureSizePixels, float2(1.0));
        if (any(cursorUV < 0.0) || any(cursorUV > 1.0)) {
            continue;
        }
        float4 cursor = float4(
            cursorTexture.sample(cursorSampler, cursorUV)
        );
        float branchStrength = branch == 0
            ? mix(0.42, 0.78, alignment)
            : mix(0.18, 0.66, alignment);
        cursor *= cursorOptics.intensity * branchStrength;
        result.rgb = result.rgb * (1.0 - cursor.a) + cursor.rgb;
        result.a = max(result.a, cursor.a);
    }
    return result;
}

static float4 bhSampleOpticalDragProxy(
    float2 sourceUV,
    float2 displayUV,
    float pathOrder,
    uint debugMode,
    constant FrameUniforms &frame,
    constant DragOpticsUniforms &dragOptics,
    texture2d_array<half> dragTexture
) {
    if (dragOptics.enabled == 0 || dragOptics.itemCount == 0 ||
        any(sourceUV < 0.0) || any(sourceUV > 1.0)) {
        return 0.0;
    }
    float directDistance = length(
        (displayUV - dragOptics.sourcePosition) * frame.resolution
    );
    if (debugMode == 34u && directDistance < 6.0) {
        return float4(0.0, 1.0, 0.25, 1.0);
    }
    if (directDistance < dragOptics.directSuppressionRadiusPixels) {
        return 0.0;
    }
    float2 iconSizeUV = dragOptics.textureSizePixels /
        max(frame.resolution, float2(1.0));
    float2 iconOrigin = dragOptics.sourcePosition -
        dragOptics.anchorPixels / max(frame.resolution, float2(1.0));
    float2 iconUV = (sourceUV - iconOrigin) /
        max(iconSizeUV, float2(1e-5));
    if (any(iconUV < 0.0) || any(iconUV > 1.0)) return 0.0;

    constexpr sampler proxySampler(
        coord::normalized,
        address::clamp_to_zero,
        filter::linear
    );
    float4 proxy = float4(
        dragTexture.sample(proxySampler, iconUV, 0u)
    );
    float orderAttenuation = exp(-0.92 * max(pathOrder, 0.0));
    float velocityAttenuation = 1.0 /
        (1.0 + length(dragOptics.velocity) * 0.12);
    float opticalGain = dragOptics.intensity * orderAttenuation *
        velocityAttenuation;
    proxy.rgb *= opticalGain;
    proxy.a *= opticalGain;
    if (debugMode == 35u && proxy.a > 0.001) {
        proxy.rgb = float3(iconUV, 0.2) * proxy.a;
    } else if (debugMode == 36u && proxy.a > 0.001) {
        proxy.rgb = float3(proxy.a);
    }
    return proxy;
}

static float4 bhGeodesicDebugColour(
    BHTraceResult trace,
    uint debugMode,
    uint stepBudget,
    constant ShaderRenderSettings &settings,
    constant FrameUniforms &frame
) {
    float value = 0.0;
    float3 colour = 0.0;
    if (debugMode == 21u) {
        const float3 statusColours[6] = {
            float3(1.0, 0.0, 1.0), float3(0.1, 0.8, 1.0),
            float3(0.0, 0.0, 0.0), float3(0.2, 1.0, 0.25),
            float3(1.0, 0.45, 0.05), float3(1.0, 0.05, 0.05)
        };
        colour = statusColours[min(trace.status, 5u)];
    } else if (debugMode == 22u) {
        colour = trace.status == BHGeodesicCaptured
            ? float3(1.0, 0.05, 0.02) : float3(0.05, 0.35, 1.0);
    } else if (debugMode == 23u) {
        value = float(trace.stepCount) / max(float(stepBudget), 1.0);
    } else if (debugMode == 24u) {
        value = saturate(trace.impactParameter / (kCriticalImpact * 2.0));
    } else if (debugMode == 25u) {
        value = saturate(trace.impactParameter / kCriticalImpact * 0.5);
    } else if (debugMode == 26u) {
        value = 1.0 - saturate(
            (trace.minimumRadius - kHorizonRadius) / 10.0
        );
    } else if (debugMode == 27u) {
        value = saturate(trace.accumulatedAngle / (4.0 * kPi));
    } else if (debugMode == 28u) {
        value = saturate(float(trace.orbitCount) / 3.0);
    } else if (debugMode == 29u) {
        value = (trace.flags & BHPassedPeriapsis) != 0u ? 1.0 : 0.0;
    } else if (debugMode == 30u) {
        value = (trace.flags & BHHitBackgroundPlane) != 0u ? 1.0 : 0.0;
    } else if (debugMode == 31u) {
        value = (trace.flags & BHHitReturningForegroundPlane) != 0u
            ? 1.0 : 0.0;
    } else if (debugMode == 32u) {
        value = saturate(trace.displacementPixels * 0.12);
    } else if (debugMode >= 47u && debugMode <= 50u) {
        float tilt = settings.diskTiltRadians +
            settings.nutationRadians * sin(frame.time * 0.17 + 0.8);
        float precession = settings.precessionEnabled != 0
            ? frame.time * (2.0 * kPi / 60.0) *
                max(settings.precessionSpeed, 0.0) : 0.0;
        float3 normal = bhSafeNormalize(float3(
            sin(tilt) * cos(precession),
            cos(tilt),
            sin(tilt) * sin(precession)
        ));
        if (debugMode == 47u) colour = normal * 0.5 + 0.5;
        if (debugMode == 48u) value = saturate(tilt / (0.5 * kPi));
        if (debugMode == 49u) value = fract(precession / (2.0 * kPi));
        if (debugMode == 50u) {
            value = saturate(
                abs(settings.nutationRadians) / (5.0 * kPi / 180.0)
            );
        }
    }
    if (all(colour == float3(0.0))) {
        colour = mix(
            float3(0.03, 0.18, 1.0),
            float3(1.0, 0.06, 0.01),
            value
        );
    }
    return float4(colour, 1.0);
}

fragment half4 blackHoleFragment(
    RasterData in [[stage_in]],
    constant FrameUniforms &frame [[buffer(0)]],
    constant ShaderRenderSettings &settings [[buffer(1)]],
    constant CursorDelaySample *cursorSamples [[buffer(2)]],
    constant CursorOpticsUniforms &cursorOptics [[buffer(3)]],
    constant DragOpticsUniforms &dragOptics [[buffer(4)]],
    texture2d<half> unifiedSceneTexture [[texture(0)]],
    texture2d<half> cursorTexture [[texture(1)]],
    texture2d_array<half> dragTexture [[texture(2)]]
) {
    constexpr sampler sceneSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float physicalMass = saturate(frame.normalizedTrashMass);
    if (physicalMass <= 1e-6 || settings.lensingEnabled == 0u) {
        // Exact M=0 identity: no jitter, scaling, mirroring, colour change,
        // seam, or transparency change is introduced by the optical pass.
        if (cursorOptics.debugMode == 33u) {
            // abs(input - identityOutput) is exactly zero.
            return half4(0.0);
        }
        return unifiedSceneTexture.sample(sceneSampler, in.uv);
    }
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

    float massScale = blackHoleVisualMassScale(
        physicalMass,
        frame.collapseProgress
    );
    // M=0 already returned through the exact identity branch. For every
    // visible mass, respect the user radius instead of allowing a large
    // hard-coded minimum to flatten most of the settings slider.
    float shadowRadius = max(settings.holeRadius * massScale, 0.003);
    // The previous 7-10x support radius made most of the local overlay an
    // opaque copy of the desktop. The disk itself fits well inside this
    // physically derived compact support, while the deflection still reaches
    // zero before the transparent edge.
    float diskSupportScale =
        max(settings.diskOuter, settings.diskInner + 0.5) /
        kCriticalImpact + 2.25;
    float support = shadowRadius * clamp(diskSupportScale, 4.25, 6.0);
    float influence = bhInfluenceFalloff(screenRadius, support);
    if (influence <= 0.0) return half4(0.0);
    float supportEdgePixels =
        max((support - screenRadius) * frame.resolution.y, 0.0);
    float supportCoverage = smoothstep(0.0, 1.5, supportEdgePixels);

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
            float2 sampleUV = clamp(
                center + displaced / float2(aspect, 1.0),
                0.0,
                1.0
            );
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
        float4 stableCursor = bhSampleThinLensCursor(
            uv, center, aspect, shadowRadius,
            frame, cursorSamples, cursorOptics, cursorTexture
        );
        // A transparent window cannot bend pixels already composited behind
        // it, so only displaced capture pixels belong in this overlay. Drop
        // sub-pixel copies of the unchanged desktop completely; otherwise a
        // large pale disc remains visible even though no lensing is happening.
        float2 deflectionUV =
            direction * deflection / float2(aspect, 1.0);
        float deflectionPixels = length(deflectionUV * frame.resolution);
        // Keep the transition approximately one pixel wide. A broad
        // semi-transparent transition shows both the undistorted desktop
        // below and the displaced capture above as two visible layers.
        float distortionCoverage = smoothstep(0.5, 1.5, deflectionPixels);
        float backgroundOpacity =
            alpha * supportCoverage * distortionCoverage;
        float3 colour = lensed * backgroundOpacity;
        alpha = backgroundOpacity;
        colour = colour * (1.0 - opticalCursor.a) + opticalCursor.rgb;
        alpha = max(alpha, opticalCursor.a);
        colour = colour * (1.0 - stableCursor.a) + stableCursor.rgb;
        alpha = max(alpha, stableCursor.a);
        return half4(half3(colour), half(alpha));
    }

    float backgroundDistance = max(settings.lensDepth, 2.0);
    float foregroundDistance = min(8.0, cameraZ * 0.65);
    BHTraceResult trace = bhTraceGeodesic(
        impact,
        cameraZ,
        backgroundDistance,
        foregroundDistance,
        frame,
        settings
    );
    if ((cursorOptics.debugMode >= 21u &&
         cursorOptics.debugMode <= 32u) ||
        (cursorOptics.debugMode >= 47u &&
         cursorOptics.debugMode <= 50u)) {
        return half4(bhGeodesicDebugColour(
            trace,
            cursorOptics.debugMode,
            settings.geodesicSteps,
            settings,
            frame
        ));
    }
    float3 background = 0.0;
    float backgroundAlpha = 0.0;
    float2 sourceUV = float2(-10.0);
    if (trace.status == BHGeodesicBackgroundHit) {
        float2 q = bhRotate(trace.backgroundHit.xy, -settings.diskRoll) /
            worldScale;
        float2 displaced = float2(q.x, -q.y);
        sourceUV = center +
            (p + (displaced - p) * influence) / float2(aspect, 1.0);
        float2 sampleUV = clamp(sourceUV, 0.0, 1.0);
        float4 sampled = float4(
            unifiedSceneTexture.sample(sceneSampler, sampleUV)
        );
        float displacementPixels = length(
            (sourceUV - uv) * frame.resolution
        );
        float distortionCoverage =
            supportCoverage * smoothstep(0.5, 1.5, displacementPixels);
        background = sampled.rgb * distortionCoverage;
        backgroundAlpha = sampled.a * distortionCoverage;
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
    // Transmittance changes the physical brightness of the captured ray, not
    // the opacity of the overlay window. Reducing alpha here reveals the
    // undistorted real desktop underneath and creates a doubled image.
    float alpha = saturate(max(backgroundAlpha,
                              max(colour.x, max(colour.y, colour.z))));
    if (trace.status == BHGeodesicReturningForegroundHit) {
        float2 foregroundPhysical = bhRotate(
            trace.foregroundHit.xy,
            -settings.diskRoll
        ) / worldScale;
        float2 foregroundSourceUV = center +
            float2(foregroundPhysical.x, -foregroundPhysical.y) /
            float2(aspect, 1.0);
        float pathOrder = max(
            0.0,
            floor((trace.accumulatedAngle - kPi) / (2.0 * kPi))
        );
        // Geodesic coordinate time is physical in geometric units; 0.018 is
        // the documented artistic mapping into useful desktop seconds.
        float travelDelay = trace.excessTravelTime * 0.018 +
            pathOrder * 0.12;
        float4 opticalCursor = bhSampleOpticalCursor(
            foregroundSourceUV, uv, travelDelay, pathOrder,
            frame, cursorSamples, cursorOptics, cursorTexture
        );
        colour = colour * (1.0 - opticalCursor.a) + opticalCursor.rgb;
        alpha = max(alpha, opticalCursor.a);
        float4 opticalDrag = bhSampleOpticalDragProxy(
            foregroundSourceUV,
            uv,
            pathOrder,
            cursorOptics.debugMode,
            frame,
            dragOptics,
            dragTexture
        );
        colour = colour * (1.0 - opticalDrag.a) + opticalDrag.rgb;
        alpha = max(alpha, opticalDrag.a);
    }
    if (trace.status == BHGeodesicCaptured &&
        all(trace.emission < float3(1e-5))) {
        // Event horizon occludes every unified-scene element.
        colour = 0.0;
        alpha = saturate(influence * smoothstep(kCriticalImpact + 0.15,
                                               kCriticalImpact - 0.1, b));
    }
    float4 stableCursor = bhSampleThinLensCursor(
        uv, center, aspect, shadowRadius,
        frame, cursorSamples, cursorOptics, cursorTexture
    );
    colour = colour * (1.0 - stableCursor.a) + stableCursor.rgb;
    alpha = max(alpha, stableCursor.a);
    colour = max(colour, 0.0);
    return half4(half3(colour * alpha), half(alpha));
}
