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
- Approaching matter redshifts and fades only at horizon crossing. Failed
  filesystem operations never enter this pass and retain the existing recoil
  animation plus visible error.

## Verification boundary

- Xcode compiles all Swift and Metal sources for Apple Silicon macOS.
- Unit coverage includes cursor history interpolation, no cross-display
  wrapping, canonical Schwarzschild constants/status, first integral, phase
  sequencing, release velocity, quality budgets, ABI layout, drag safety and
  Trash transaction behavior.
- A screenshot or runtime visual claim is made only after launching the current
  Release artifact and inspecting a real capture.
