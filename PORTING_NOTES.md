# GLSL to Metal porting notes

This is a living traceability record. “Direct translation” means the formula
and role are retained; syntax, safety guards, and explicit parameters may
differ.

| Original GLSL symbol | Metal symbol | Status | Important differences |
| --- | --- | --- | --- |
| `mainImage` | `blackHoleFragment` | Adapted | Metal entry point consumes explicit buffers and the unified local scene. |
| `hash21` | `bhHash21` | Direct translation | Metal `fract`, `dot`; no semantic change. |
| `vnoiseWrapY` | `bhWrappedNoise` | Direct translation | Period denominator guarded. |
| `mirrorUV` | — | Deliberately removed | Desktop coordinates clamp; they must never wrap across displays. |
| `rot` | `bhRotate` | Direct translation | Explicit `float2`. |
| `lissa` | — | Replaced because Ghostty-specific | Window position is stored per display. |
| `blackbody` | `bhBlackbody` | Direct translation | Temperature clamped before logarithms. |
| `stars` | `bhStars` | Adapted | Time is an explicit argument. |
| weak-field branch in `mainImage` | `bhWeakLensCoordinate` | Adapted | Shared callable coordinate/falloff function; mass and active-region coordinates are explicit. |
| `B_CRIT` | `kCriticalImpact` | Direct translation | `constexpr` Metal constant. |
| near-field initialization | `BHTraceResult` / `bhTraceGeodesic` | Rewritten for canonical units | Finite observer, impact parameter, first integral, status and flags. |
| leapfrog acceleration | `bhOrbitDerivative` / `bhRK4Step` | Replaced for correctness | Integrates `u''=-u+3u²`; bounded at 512 steps. |
| horizon tests | `BHGeodesicCaptured` | Rewritten for canonical units | Capture occurs at `r<=2(1+epsilon)`. |
| thin-plane sign crossing | `bhAccumulateDiskCrossing` | Adapted | Explicit inout HDR emission/transmittance. |
| disk radial band | `bhDiskBand` | Direct translation | Sanitized radii arrive via settings. |
| Keplerian pattern | `bhDiskStreaks` | Direct translation | Runtime settings and explicit time/dilation. |
| local time dilation | `bhLocalDilation` | Direct translation | Guarded `sqrt`. |
| Doppler/redshift `g` | `bhRelativisticShift` | Direct translation | All normalizations and denominator are guarded. |
| Shakura–Sunyaev profile | `bhTemperatureProfile` | Direct translation | Inputs sanitized. |
| disk HDR tone map | `bhToneMapEmission` | Direct translation | Kept separate from background colour. |
| terminal `texture(iChannel0)` | `unifiedSceneTexture.sample` | Replaced because Ghostty-specific | Rear scene only; cursor/active drag are separate foreground optical sources. |
| token decode functions | — | Replaced because Ghostty-specific | Real Trash statistics drive mass. |
| Pomodoro schedule | — | Replaced because Ghostty-specific | No work timer in the product. |
| demo tour | `RenderSettings.applyAppearancePreset` | Adapted | Presets update uniforms live. |
| `DiskLook` | `ShaderRenderSettings` | Adapted | Adds bloom, particles, scale, interaction, and mass controls. |
| distance `window` | `bhInfluenceFalloff` | Adapted | Smooth compact-support curve reaches exactly zero with continuous edge. |
| event-horizon mask | `bhEventHorizonMask` | Newly implemented | Shared by all unified-scene elements and testable on CPU. |
| cursor colour data channel | `InteractionUniforms` | Replaced because Ghostty-specific | Real cursor stays untouched; only an app-owned ghost participates. |
| — | `sceneAssemblyFragment` | Newly implemented | Builds the unified scene texture before lensing. |
| — | `bhSampleOpticalCursor` / `bhSampleOpticalDragProxy` | Newly implemented | Returning foreground-plane hits only; direct OS images stay external. |
| — | `fileMeshVertex` / `fileAbsorptionUpdateKernel` | Newly implemented | 16×16 icon mesh followed by unified GPU large-fragment/fine-particle physics. |
| — | `fileTrailVertex` | Newly implemented | Short trails orient opposite actual particle velocity. |
| — | `particleUpdateKernel` / particle passes | Newly implemented | GPU particle state and post-lensing Hawking emission. |
| — | `bloomExtract` / `bloomBlur` | Newly implemented | Downsampled HDR post-processing. |
| — | `temporalAAFragment` | Newly implemented | Jitter history, neighborhood clamp/rejection, and spatial fallback during major motion. |
| — | `transparentCompositeFragment` | Newly implemented | Tone-mapped premultiplied-alpha transparent output; Swift applies active-bounds scissor. |

## Current deviations

- The source shader's pseudo-Newtonian leapfrog was replaced with the requested
  canonical Schwarzschild RK4 reference, capped at 512 steps.
- Ghostty's opaque terminal sample always emitted alpha 1. The desktop app
  derives alpha from lens/disk/star/proxy energy and keeps untouched pixels
  transparent.
- The source’s nonphysical work-area shield is removed. A continuously smooth
  local influence boundary replaces it.
- The direct macOS cursor and Finder drag artwork remain system-composed.
  Cached app-owned textures enter only the returning-foreground optical pass.

## Phase status (2026-07-27)

Implemented: source analysis, native two-window foundation, canonical RK4
geodesics, finite rear/returning planes, ScreenCaptureKit and foreground
retrolensing, delayed cursor history, transaction-safe deformable icon matter,
GPU fragmentation/particles/trails, autonomous per-display movement,
tilt/precession/nutation, shadow-safe bloom, locally rejecting TAA, diagnostics,
Trash monitoring, settings, and Debug-only non-mutating simulations.

The remaining verification boundary is real source-versus-port screenshot
capture and hardware performance profiling. Neither is represented as
completed or measured.
