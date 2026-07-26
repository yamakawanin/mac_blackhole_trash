# BlackHole Trash porting plan

## Source inventory

The rendering reference is the read-only checkout at
`ghostty-blackhole/`:

- `blackhole.glsl` — 591-line Ghostty/Shadertoy-style fragment shader.
- `README.md` — physical model, operating modes, setup, and tuning notes.
- `tuner/` — SwiftUI parameter editor. `ParamSpec.swift` is the canonical
  grouping/range/preset reference; `ShaderStore.swift` is Ghostty hot-reload
  plumbing and is not reused.
- `presets-grid.png` and `demo.gif` — visual references.
- `claude-token.py` — Ghostty cursor-colour data channel, replaced here.
- `LICENSE` — MIT, Copyright (c) 2026 s13k <s13k@pm.me>.

The checkout's verified `origin` is
`https://github.com/s0xDk/ghostty-blackhole`.

The reference checkout is not part of the application target and remains
unmodified.

## Source shader structure

`mainImage(out vec4, in vec2)` is the only entry point. It:

1. Normalizes `fragCoord`, converts Ghostty's top-down Y coordinate, chooses a
   source `DiskLook`, and computes a mode-dependent intensity, radius, and
   centre.
2. Converts screen coordinates to Schwarzschild units such that the apparent
   shadow radius is `B_CRIT = 3*sqrt(3)/2`.
3. Uses a continuous Gaussian distance window and work-area shield.
4. Uses a finite-camera weak-field fit outside `diskOuter + 3`.
5. Inside that radius, integrates null geodesics from `(impact, Z0)` with a
   kick-drift-kick (leapfrog) scheme.
6. Tests every integration segment for a thin accretion-disk plane crossing,
   accumulates HDR disk emission, and attenuates background transmittance.
7. Projects escaped rays to a background plane, samples a mirrored background,
   adds lensed procedural stars, tone-maps disk emission, and emits the result.

Helper symbols are `hash21`, `vnoiseWrapY`, `mirrorUV`, `rot`, `lissa`,
`blackbody`, and `stars`. Token/Pomodoro/demo functions are application-state
concerns and are replaced by real Trash mass plus explicit demo controls.

## Coordinates, textures, and colour

- GLSL `fragCoord` is top-down in Ghostty. Metal fragment position is
  top-left for the MTK drawable in this application; `uv.y` is kept top-down
  for scene-texture sampling and is explicitly negated only when entering the
  y-up physical frame.
- Screen offsets are aspect-corrected in units of render-target height.
- The physical system is rolled in its screen plane before geodesic tracing.
- The background/scene texture uses normalized coordinates and clamp-to-edge
  sampling; the port keeps `mirrorUV` to preserve the source's mirrored repeat.
- The local scene target and black-hole target are `rgba16Float`. Final output
  is premultiplied alpha into a transparent `bgra8Unorm_srgb` drawable.
- Swift matrices are avoided in the physical pass; explicit vector formulas
  preserve GLSL multiplication order.

## Physical and visual model

### Null geodesics and the critical region

Units set the Schwarzschild radius to one. Parallel camera rays begin at
`x=(impact.x, impact.y, Z0)`, `v=(0,0,-1)`, conserve `h²=dot(impact,impact)`,
and integrate

`a = -(3/2) h² x / r⁵`.

Each adaptive step uses a symmetric kick-drift-kick update. A ray is captured
at `r < 1`; the far-observer critical impact parameter is
`b_crit=3*sqrt(3)/2`, and exhausted rays still within `r < 2` are treated as
captured. This produces the event-horizon shadow and winding close to the
`r=1.5` photon sphere. Disk crossings on winding rays create the photon ring
and higher-order images rather than a separately painted circle.

### Near/far lensing

Near rays use numerical integration. Rays outside `diskOuter+3` use the source
finite-camera fit:

`disp=(2/W²)/screenRadius * (1.29u+0.07) *
max(lensDepth-2.14u+0.75,0)`.

The far branch applies mild RGB channel offsets. Both branches share the same
centre, mass-scaled Schwarzschild mapping, compact quintic influence falloff, and
event-horizon rules. Division, square-root, normalization, and projection
denominators are guarded.

### Background and unified scene

Ghostty's `iChannel0` terminal texture becomes `unifiedSceneTexture`.
Procedural stars or the latest captured background are assembled first with
failure/ejection proxies. The optical cursor remains a separate texture source:
`blackHoleFragment` evaluates the same escaped-ray source coordinate and uses
path travel delay to select one of 64 interpolated history buckets. Successful
file matter is a deliberate post-lensing physical pass so it can approach and
cross the rendered horizon without becoming part of the captured desktop.

ScreenCaptureKit is optional. When unavailable or denied, the scene label and
documentation state that only application-rendered/fallback content is lensed.
Captured cursor output is disabled.

### Accretion disk

The thin disk normal is tilted by inclination; every sign change across the
plane is interpolated to a crossing. Crossings between sanitized inner/outer
radii contribute:

- a soft radial band and wrapped two-octave streak noise;
- Keplerian `r^-1.5` pattern speed;
- local time dilation `sqrt(max(1-1.5/r, .02))`;
- Shakura–Sunyaev-inspired temperature
  `(rin/r)^.75 * (1-sqrt(rin/r))^.25 / .488`;
- blackbody colour;
- gravitational/Doppler factor
  `g=sqrt(1-1.5/r)/(1+beta*dot(gasDirection,rayDirection))`;
- `g^beamingExponent` brightness and front-to-back opacity.

Disk emission is accumulated in HDR and tone-mapped with
`1-exp(-emission*exposure)`.

### Stars, time, and post-processing

The sparse procedural star field is indexed by the escaped/lensed ray
direction, preserving lensed arcs. Disk streak time is multiplied by local
dilation and mass-driven global dilation. Bloom extracts HDR highlights into
downsampled targets. TAA uses temporal jitter, reusable history, neighborhood
clamping and history rejection; major motion uses a small spatial AA fallback.
History resets after resize, position/bounds/settings changes and major scene
events.

## Performance controls

The renderer allocates a local square active target around the influence
radius, proxy orbit, bloom envelope, and particle envelope. Geodesic work is
never dispatched for the display outside this rectangle. The transparent
display-sized overlay receives only a scissored composite. Quality presets
control internal scale, geodesic step limit (the shader has a fixed safe loop
cap and exits at the uniform limit), bloom, and particle count. Rendering is
paused when hidden/static and rises to 60 FPS during hover, drag, consumption,
or collapse. No filesystem work occurs in the draw loop.

## Ghostty replacements

- Token colour channel and `TOKEN_LEVEL` → logarithmic real Trash mass or demo
  mass.
- Pomodoro and `iDate` → removed.
- Lissajous terminal drift → stored per-display desktop position plus subtle
  mass-driven idle motion.
- `iChannel0` terminal content → unified local scene texture.
- Ghostty cursor uniforms → OS pointer polling plus a bounded two-second
  `CursorHistoryManager`; the app-owned arrow texture is sampled only through
  the geodesic result and never replaces the real pointer.
- Shader constants and recompilation → live `RenderSettings` uniform data.
- Ghostty reload/tuner scripts → app Settings and presets.
- Work-area shield → local influence falloff and transparent active bounds.

## Uniform mapping

| Ghostty / GLSL | macOS / Metal |
| --- | --- |
| `iResolution` | `FrameUniforms.resolution` |
| `iTime` | `FrameUniforms.time` |
| `iTimeDelta` | `FrameUniforms.deltaTime` |
| `iFrame` | `FrameUniforms.frameIndex` |
| `iChannel0` | `unifiedSceneTexture` |
| `iDate` | Removed; no Pomodoro clock |
| `iCurrentCursor` | `InteractionUniforms.currentPosition` |
| `iPreviousCursor` | `InteractionUniforms.previousPosition` |
| `iTimeCursorChange` | `InteractionUniforms.stateChangeTime` |
| `iCurrentCursorColor` | Removed; optical cursor retains the OS arrow texture |
| `iPreviousCursorColor` | Removed; no Ghostty token channel |
| `TOKEN_LEVEL` | `FrameUniforms.normalizedTrashMass` |
| `HOLE_RADIUS` | `RenderSettings.holeRadius` |
| `LENS_DEPTH` | `RenderSettings.lensDepth` |
| `STAR_GAIN` | `RenderSettings.starGain` |
| `DISK_INNER` / `DISK_OUTER` | `RenderSettings.diskInner` / `.diskOuter` |
| `DISK_INCL` / `DISK_ROLL` | `RenderSettings.diskInclination` / `.diskRoll` |
| `DISK_GAIN` / `DISK_OPACITY` | `RenderSettings.diskEmission` / `.diskOpacity` |
| `DISK_TEMP` | `RenderSettings.diskTemperature` |
| `DOPPLER_MIX` / `DISK_BEAM` | `RenderSettings.dopplerMix` / `.beamingExponent` |
| `DISK_SPEED` / `DISK_WIND` | `RenderSettings.diskSpeed` / `.diskWinding` |
| `DISK_CONTRAST` | `RenderSettings.diskContrast` |
| `EXPOSURE` | `RenderSettings.exposure` |
| `N_STEPS` | `RenderSettings.geodesicSteps` (bounded by shader cap) |
| `B_CRIT` | shared constant `kCriticalImpact` |
| `fragCoord` | fragment `position` |
| `mainImage` | `blackHoleFragment` |

## Verification

- Compile the `.xcodeproj` with the macOS 14 deployment target.
- Run unit tests for mass mapping, drop validation/state safety, shared lens
  mapping/falloff, interaction bounds, settings, and Trash enumeration.
- Use Metal shader compilation as the first finite-output/static guard.
- Store source and Metal captures in `Documentation/ShaderComparisons/`.
  Until an automated Ghostty capture is available, use the reproducible
  instructions there; no image is fabricated.
