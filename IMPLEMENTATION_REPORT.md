# Optical cursor and file absorption implementation report

## Cursor optics

- `CursorHistoryManager` stores up to two seconds at a bounded 120 Hz capacity
  and uploads 64 interpolated delay buckets per frame.
- `CursorTextureProvider` snapshots the standard macOS arrow as an
  application-owned texture. The real pointer stays OS-composed and
  ScreenCaptureKit keeps `showsCursor = false`.
- `BlackHolePort.metal` records minimum radius, winding angle, travel distance
  and step count while tracing. The escaped ray's source UV samples both the
  unified desktop scene and the optical cursor source.
- Excess path length and winding order choose the historical cursor position.
  Primary images are strongest; higher orders become progressively dimmer.
- A direct-position exclusion radius prevents an ordinary synthetic duplicate
  underneath the real pointer. Cursor UVs clamp out instead of wrapping across
  displays.
- `SchwarzschildCursorRay` is a CPU RK4 reference for
  `u'' = -u + 3u²` in canonical `G = c = M = 1` units, with horizon `2M`,
  photon sphere `3M`, and critical impact `3√3 M`.

## File absorption

- Filesystem and animation state stay separate. The application still waits
  for an accepted mouse-release drop and calls `FileManager.trashItem`.
- `FileAbsorptionEvent` exposes committed, capture, tidal stretch,
  fragmentation, infall, horizon crossing and completed phases.
- The post-lensing Metal pass preserves release angular momentum, applies
  radial stretch/tangential compression, and breaks each cached icon into
  coherent textured fragments.
- Quality presets render 12/18/24/32 large fragments per detailed file and
  300/600/1000/1500 fine particles. Reduced Motion omits the fine-particle
  pass.
- Fine particles run in `fileAbsorptionUpdateKernel` with a softened
  inverse-square field, capped delta time, two semi-implicit substeps,
  release-velocity inheritance, turbulence and finite-value recovery.
- Approaching matter redshifts and fades only at horizon crossing. Failed
  filesystem operations never enter this pass and retain the existing recoil
  animation plus visible error.
- Settings expose animation enablement, capture, tidal, fragmentation,
  particle, redshift, near-horizon slowing, duration and response controls.

## Temporal and diagnostic integration

- TAA compares current and historical colour/alpha and locally rejects rapidly
  changing optical cursor, fragment and dust pixels. Photon-ring pixels use a
  reduced history weight without resetting the whole frame.
- Bloom extraction and resolve both mask the event-horizon interior.
- Debug builds expose ten cursor views and ten absorption/transaction views.
  Cursor source mode uses a red real-source marker and green selected-history
  marker; normal optical images retain their cursor colour.

## Modified-file map

- `AppState.swift`: exposes visual absorption enablement while leaving Trash
  state authoritative.
- `DragDropView.swift`: snapshots release position and velocity before the
  asynchronous Trash transaction.
- `BlackHoleWindowController.swift`: converts global cursor/release data into
  per-display local coordinates and starts successful absorption only on the
  originating display.
- `FrameUniforms.swift` / `SharedTypes.h`: matching cursor-delay, optical and
  file-matter ABI.
- `RenderSettings.swift`, `SettingsStore.swift`, `SettingsView.swift`: optical,
  absorption and debug controls plus non-destructive legacy-settings merging.
- `MetalRenderer.swift`: fixed cursor delay upload, separate cursor source,
  post-lensing file render pipelines, GPU compute integration, quality budgets,
  local frame-rate changes and pass ordering.
- `SceneAssembly.metal`: removes scene-baked cursor/consumption duplicates while
  retaining background, drag-preview and failure-ejection content.
- `BlackHolePort.metal`: path metrics, delayed optical cursor sampling, direct
  suppression, path-order attenuation and cursor debug views.
- `FileAbsorption.metal`: coherent icon fragmentation, GPU particle integration,
  icon-colour sampling, redshift/extinction and matter debug views.
- `PostProcessing.metal`: local TAA rejection and shadow-safe bloom.
- `CursorOptics/*`: bounded history, OS arrow texture/hotspot, state and
  canonical RK4 reference.
- `Absorption/*`: event phases, controller, release tracking, icon colour helper
  and CPU physics reference.
- `Tests/*`: optics, absorption physics, ABI, render-pass, safety and settings
  migration coverage.
- `README.md` / `PORTING_PLAN.md`: updated architecture, use, safety and
  verification boundaries.

## Verification boundary

- Xcode compiles all Swift and Metal sources for Apple Silicon macOS.
- Unit coverage includes cursor history interpolation, no cross-display
  wrapping, canonical Schwarzschild constants/status, first integral, phase
  sequencing, release velocity, quality budgets, ABI layout, drag safety and
  Trash transaction behavior.
- A screenshot or runtime visual claim is made only after launching the current
  Release artifact and inspecting a real capture.

## Reproduce

```sh
xcodebuild -project BlackHoleTrash.xcodeproj \
  -scheme "BlackHole Trash" -configuration Debug \
  -derivedDataPath /tmp/blackhole-tests test CODE_SIGNING_ALLOWED=NO

xcodebuild -project BlackHoleTrash.xcodeproj \
  -scheme "BlackHole Trash" -configuration Release \
  -derivedDataPath /tmp/blackhole-release build
```
