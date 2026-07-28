# BlackHole Trash implementation report

## Architecture and safety

The application remains native SwiftUI/AppKit + ScreenCaptureKit + Metal.
`AppState` owns persistent preferences. `BlackHoleWindowController` owns one
overlay, drop target, renderer, capture session, and motion controller per
display. The overlay ignores input; the transparent `DropTargetWindow` alone
receives clicks, context menus, manual moves, and Finder drops.

Finder release remains the safety boundary. `DragDropView` validates file URLs
and calls `FileManager.trashItem` only after AppKit accepts mouse release.
Before the result, only reversible foreground optics are shown. Successful
items become committed GPU matter; failed items use the rejection animation
and retain their error. No shell deletion or private Finder API is used.

## Physically grounded optics

`BlackHolePort.metal` uses canonical Schwarzschild units `G = c = M = 1`:

- event horizon `r = 2M`;
- photon sphere `r = 3M`;
- critical impact `b_c = 3√3 M`;
- null orbit equation `u'' = -u + 3u²`;
- bounded adaptive RK4, with 64/128/256/384/512-step quality budgets;
- finite-observer impact parameter, periapsis detection, ray status and flags;
- segment intersections with rear and returning foreground source planes;
- coordinate travel-time accumulation and a documented artistic seconds map.

Captured rays generate the shadow. Rear desktop pixels use the background hit.
Returning foreground rays sample the cursor or Finder drag texture. A stable
two-branch thin-lens cursor solution complements the discrete foreground
intersection near exact alignment, where a tiny cursor source can otherwise
fall between all sampled geodesics.
The real cursor and direct Finder image remain drawn and controlled by macOS.
Cursor history is a bounded ring buffer uploaded as 64 interpolated delay
buckets; path order attenuates higher-order images and direct suppression
prevents an ordinary duplicate under the real pointer.

The zero-mass path returns `unifiedSceneTexture` at the original unjittered UV.
The debug identity-difference mode is therefore exactly black. Scene sampling
uses clamp-to-edge and never wraps content across displays.

The real Trash state uses a small `0.18` idle mass floor so an empty or
temporarily unreadable Trash never makes its drop target impossible to find.
The explicit Empty diagnostic still supplies true `M=0` and continues to
exercise the exact identity branch.

Live Desktop is now the default background and Procedural Stars is no longer a
product option. If capture is disabled, denied, or fails to start, the app
keeps Live Desktop selected, reports the permission/capture state, and never
silently substitutes synthetic stars or represents a missing texture as real
desktop distortion.

## GPU file matter

After a successful Trash result, each detailed icon follows this hierarchy:

1. recognizable 16×16 deformable textured mesh;
2. coherent textured large fragments;
3. icon-coloured fine particles;
4. velocity-oriented, varied short trails;
5. horizon extinction followed by a small damped response.

Large fragments and fine particles share one fixed 2,048-entry GPU buffer.
The compute kernel uses three semi-implicit substeps with a maximum frame step
of 1/60 second, softened inverse-square gravity, inherited release velocity and
angular momentum, secondary turbulence, gradual disk-plane alignment,
gravitational redshift, lapse-based apparent slowing, and finite-value
recovery. No fixed spiral function or CPU particle integration remains.

## Motion and orientation

Each display has an independent deterministic-noise motion controller with
idle, user-drag, approach, hover, absorbing, locked, and return-to-idle states.
It caps speed at 30 points/second, steers gradually inside the display safe
region, slows within 2.6 drop radii, anchors throughout absorption, and resumes
over 1.25 seconds. The overlay crop, visual center, drop target, diagnostics,
and ScreenCaptureKit crop move together; no transition crosses a display.
Position lock is authoritative and disables translation.

The thin accretion structure defaults to a subtle 3.5° tilt, 0.18 precession
speed, and 0.5° nutation. Runtime values are capped at 6°, 0.5, and 1.25° so
older saved preferences cannot restore the earlier exaggerated motion.
Fragment velocity aligns gradually with the projected plane. These parameters
never move the circular horizon or interactive target. Post-lensing Hawking
particles fade to zero before the event horizon, keeping its interior black.

## Temporal and post-processing behavior

Bloom is masked at extraction and resolve so it cannot fill the shadow. TAA
uses neighborhood clamping and local colour/alpha rejection, with reduced
history around the photon ring. History resets on resize, settings/background
changes, manual or autonomous crop motion, display changes, and absorption
start/completion. Simulated cursor delay comes from the cursor-history table,
not TAA history.

## Settings and diagnostics

Settings expose lensing enablement, quality, reference 512-step RK4, autonomous
movement and speed, lock, local perturbation, cursor optics and delay,
foreground drag optics, file absorption and its independent quality,
tidal/fragment/particle/redshift/slowing controls, precession/tilt/nutation,
and debug mode. Black-hole radius supports both a slider and direct numeric
entry from `0.005` through `0.160`; the renderer, horizon extinction, bloom
mask, TAA rejection, and active bounds all consume that setting rather than a
larger fixed minimum. The context menu remains localized in English and
Chinese.

The black-hole context menu now opens an owned native `NSWindow` hosting the
settings view instead of relying on the SwiftUI `showSettingsWindow:` selector,
which is unreliable for a no-Dock accessory app. The invisible interaction
window covers the visible photon ring while the smaller 62-point commit radius
continues to gate destructive drops.

Live Desktop is restored and attempted by default. ScreenCaptureKit startup is
the authoritative runtime check because CoreGraphics preflight may remain
stale until relaunch. The app
rechecks automatically when it becomes active, retries automatically on the
next launch, distinguishes “restart required” from denial, and provides
buttons to open the Screen Recording pane, recheck, or quit to apply a newly
granted permission.
The startup and recheck paths explicitly invoke
`CGRequestScreenCaptureAccess()` when preflight is false; they no longer retry
ScreenCaptureKit without first resolving the system authorization request.

The packaged local app is ad-hoc signed with a stable identifier-only
designated requirement. This requires one re-approval when migrating from the
old cdhash identity, but subsequent local rebuilds no longer invent a new
designated identity for Screen Recording.

Show During Drag Only no longer hides the overlay at the instant a Trash
transaction succeeds. Success and rejection paths calculate their visual
completion time and hide only after absorption/ejection cleanup.

Debug views cover geodesic status and metrics, cursor/drag source optics,
absorption fields and hierarchy, zero-mass identity, disk orientation, plus a
diagnostic overlay for logical/visual/drop centers, safe region, current and
desired velocities, boundary force, slowdown, state, and anchor.

## Build and test

```sh
xcodebuild -downloadComponent MetalToolchain
xcodebuild -project BlackHoleTrash.xcodeproj \
  -scheme "BlackHole Trash" -configuration Debug \
  -derivedDataPath /tmp/blackhole-tests \
  CODE_SIGNING_ALLOWED=NO ENABLE_HARDENED_RUNTIME=NO test

xcodebuild -project BlackHoleTrash.xcodeproj \
  -scheme "BlackHole Trash" -configuration Release \
  -derivedDataPath /tmp/blackhole-release build
```

The local sandbox may block the Metal downloadable toolchain and macOS
`testmanagerd`; in that environment the same commands must run with normal
host permissions.

## Physical versus inspired versus artistic

- Physically grounded: canonical Schwarzschild null-orbit equation, RK4,
  horizon/photon-sphere/critical-impact constants, ray capture, finite observer
  impact, periapsis, plane hits, path order, and coordinate travel time.
- Physically inspired desktop scaling: 2D softened matter gravity, tidal
  stretching, release angular momentum, plane alignment, redshift/extinction,
  precession, and autonomous safe-region motion.
- Artistic controls: geometric-units-to-seconds mapping, displayed hole size,
  disk emission/streak appearance, bloom, perturbation amplitude, response
  amplitude, quality budgets, and movement speed.

## Changed-file map

- `App/*`, `Settings/*`, `UI/*`: persistent controls, localized settings,
  diagnostics, and settings-window sizing.
- `Window/*`, `Motion/*`: aligned per-display movement and state machine.
- `Capture/*`, `CursorOptics/*`: real-desktop and foreground history sources.
- `DragDrop/*`, `Absorption/*`: safe transaction transition and event state.
- `Renderer/*`, `Shaders/*`: canonical optics, GPU matter, trails, bloom/TAA.
- `Tests/*`: coordinate, safety, motion, physics, source-invariant, and ABI
  coverage.

Runtime screenshots and visual observations must only be claimed after
launching the exact artifact under test; build/test success alone is not a
visual proof.
