# GLSL to Metal porting notes

This is a living traceability record. “Direct translation” means the formula
and role are retained; syntax, safety guards, and explicit parameters may
differ.

| Original GLSL symbol | Metal symbol | Status | Important differences |
| --- | --- | --- | --- |
| `mainImage` | `blackHoleFragment` | Adapted | Metal entry point consumes explicit buffers and the unified local scene. |
| `hash21` | `bhHash21` | Direct translation | Metal `fract`, `dot`; no semantic change. |
| `vnoiseWrapY` | `bhWrappedNoise` | Direct translation | Period denominator guarded. |
| `mirrorUV` | `bhMirrorUV` | Direct translation | Used before scene sampling. |
| `rot` | `bhRotate` | Direct translation | Explicit `float2`. |
| `lissa` | — | Replaced because Ghostty-specific | Window position is stored per display. |
| `blackbody` | `bhBlackbody` | Direct translation | Temperature clamped before logarithms. |
| `stars` | `bhStars` | Adapted | Time is an explicit argument. |
| weak-field branch in `mainImage` | `bhWeakLensCoordinate` | Adapted | Shared callable coordinate/falloff function; mass and active-region coordinates are explicit. |
| `B_CRIT` | `kCriticalImpact` | Direct translation | `constexpr` Metal constant. |
| near-field initialization | `BHGeodesicState` / `bhTraceGeodesic` | Rewritten for Metal | State/result structs split across headers; loop has fixed cap plus runtime step count. |
| leapfrog acceleration | `bhAcceleration` | Direct translation | Radius denominator is clamped to avoid NaN/Inf. |
| horizon tests | `bhTraceGeodesic.captured` | Direct translation | Same `r<1`; exhausted near rays use source `r<2` rule. |
| thin-plane sign crossing | `bhAccumulateDiskCrossing` | Adapted | Explicit inout HDR emission/transmittance. |
| disk radial band | `bhDiskBand` | Direct translation | Sanitized radii arrive via settings. |
| Keplerian pattern | `bhDiskStreaks` | Direct translation | Runtime settings and explicit time/dilation. |
| local time dilation | `bhLocalDilation` | Direct translation | Guarded `sqrt`. |
| Doppler/redshift `g` | `bhRelativisticShift` | Direct translation | All normalizations and denominator are guarded. |
| Shakura–Sunyaev profile | `bhTemperatureProfile` | Direct translation | Inputs sanitized. |
| disk HDR tone map | `bhToneMapEmission` | Direct translation | Kept separate from background colour. |
| terminal `texture(iChannel0)` | `unifiedSceneTexture.sample` | Replaced because Ghostty-specific | Scene includes fallback/capture, proxies, cursor echo, and lensable particles. |
| token decode functions | — | Replaced because Ghostty-specific | Real Trash statistics drive mass. |
| Pomodoro schedule | — | Replaced because Ghostty-specific | No work timer in the product. |
| demo tour | `RenderSettings.applyAppearancePreset` | Adapted | Presets update uniforms live. |
| `DiskLook` | `ShaderRenderSettings` | Adapted | Adds bloom, particles, scale, interaction, and mass controls. |
| distance `window` | `bhInfluenceFalloff` | Adapted | Smooth compact-support curve reaches exactly zero with continuous edge. |
| event-horizon mask | `bhEventHorizonMask` | Newly implemented | Shared by all unified-scene elements and testable on CPU. |
| cursor colour data channel | `InteractionUniforms` | Replaced because Ghostty-specific | Real cursor stays untouched; only an app-owned ghost participates. |
| — | `sceneAssemblyFragment` | Newly implemented | Builds the unified scene texture before lensing. |
| — | `sceneAssemblyFragment` cursor branch | Newly implemented | Up to three positions from fixed storage and a cached arrow-mask texture; the OS cursor stays external. |
| — | `particleUpdateKernel` / particle passes | Newly implemented | GPU particle state and post-lensing Hawking emission. |
| — | `bloomExtract` / `bloomBlur` | Newly implemented | Downsampled HDR post-processing. |
| — | `temporalAAFragment` | Newly implemented | Jitter history, neighborhood clamp/rejection, and spatial fallback during major motion. |
| — | `transparentCompositeFragment` | Newly implemented | Tone-mapped premultiplied-alpha transparent output; Swift applies active-bounds scissor. |

## Current deviations

- The source shader integrates 48 steps. The Metal loop has a compile-time
  ceiling of 96 and uses a uniform quality limit so settings do not require
  recompilation.
- Ghostty's opaque terminal sample always emitted alpha 1. The desktop app
  derives alpha from lens/disk/star/proxy energy and keeps untouched pixels
  transparent.
- The source’s nonphysical work-area shield is removed. A continuously smooth
  local influence boundary replaces it.
- Actual macOS cursor and Finder drag artwork never enter the Metal pipeline.
  The port only includes bounded app-owned proxy representations.

## Phase status (2026-07-26)

Implemented: source analysis, native two-window foundation, core shader port,
dynamic local active bounds, ScreenCaptureKit/selected-image/procedural
backgrounds, unified scene assembly, cached icon consumption and failed-item
ejection, fixed-buffer cursor afterimages, bloom, TAA with spatial fallback,
GPU Hawking particles, adaptive diagnostics, per-display repositioning,
debounced Trash monitoring, confirmed Empty Trash, live presets/settings, and
Debug-only non-mutating simulations.

The remaining verification boundary is real source-versus-port screenshot
capture and hardware performance profiling. Neither is represented as
completed or measured.
