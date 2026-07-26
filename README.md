# BlackHole Trash

BlackHole Trash is a native macOS 14+ menu-bar utility and transparent desktop
Trash target. Its Metal renderer is ported and adapted from
[ghostty-blackhole](https://github.com/s0xDk/ghostty-blackhole), including the
Schwarzschild geodesic tracer, disk crossings, relativistic disk lighting,
weak-field handoff, and procedural sky. It is not merely “inspired by” that
renderer; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

> A real Release/Metal readback of the aligned cursor lensing diagnostic is in
> `Documentation/ShaderComparisons/metal-cursor-optics-aligned.png`.
> Reproducible capture and future Ghostty comparison instructions are in
> `Documentation/ShaderComparisons/README.md`.

## Build

Requirements: Apple Silicon recommended, macOS 14+, Xcode 16 or newer, and
Xcode's downloadable Metal Toolchain component.

```sh
xcodebuild -downloadComponent MetalToolchain
xcodebuild -project BlackHoleTrash.xcodeproj \
  -scheme "BlackHole Trash" -configuration Debug build
```

Open `BlackHoleTrash.xcodeproj` to run or archive the application. The built
app is independent of Ghostty, Claude Code, and terminal windows.

The workspace also contains an Apple-Silicon Release artifact at
`dist/BlackHole Trash.app`. It is ad-hoc signed for local verification, not
Developer ID signed or notarized for public distribution.

## Use and safety

Drag Finder files/folders over the lower-right black hole and release inside
the drop zone. Approaching/withdrawing causes visual feedback only. The app
does not mutate a file until AppKit accepts the released drop, then calls
`FileManager.trashItem`. Only successful operations receive the consumption
animation; failures are shown with their real error.

**Empty Trash…** shows a native confirmation containing item count and size.
It permanently removes current Trash contents through `FileManager` and reports
partial failure.

The transparent visual overlay ignores mouse events. A smaller transparent
window remains available as the Finder drop destination. Display modes are
Desktop Only, Always on Top, and Show During Drag Only.

Right-click the black hole to open **Settings…**, change its display mode,
unlock its position, or empty Trash. Settings begins with a **Language / 语言**
picker; choosing English or 简体中文 updates the app controls immediately.
Disabling position locking makes the transparent target draggable without
adding a visible border or ring. Move the pointer across the black hole to see
delayed primary and higher-order optical images. These images use the same
geodesic source coordinate as the desktop and do not resize the black hole.

For real-desktop lensing, open Settings → Permissions and select **Live
Desktop**, then approve the explanation and macOS Screen Recording request.
Without that permission, macOS desktop pixels cannot be distorted; the
Live Desktop layer remains transparent rather than showing pixel-like
procedural stars. Select Procedural Stars explicitly if that background is
desired.
If Live Desktop is already selected but capture is inactive, use **Enable /
Retry Live Desktop Lensing…** in Settings or directly in the black-hole
right-click menu.

## Unified gravitational field

The procedural background, selected image, opt-in live desktop, and
failed-item ejection proxies are assembled into one local HDR scene texture.
The optical cursor is intentionally a separate source: the geodesic pass uses
its own source coordinate, path order and excess travel time to sample a fixed
64-bucket, two-second cursor history. This avoids drawing an ordinary duplicate
under the real pointer while still producing delayed primary and higher-order
images close to the photon ring.

Successful file moves enter a separate post-lensing matter pass. Cached file
icons retain release angular momentum, stretch radially, compress tangentially,
break into icon-textured fragments and fine particles, redshift, slow, and
vanish at the horizon. This pass starts only after `FileManager.trashItem`
succeeds; failures rebound and retain their filesystem error.
Fine matter uses a GPU compute pass with softened inverse-square gravity and
bounded semi-implicit substeps rather than a fixed spiral tween.

The actual macOS pointer and Finder drag artwork are composed by macOS and are
never hidden, moved, replaced, or claimed as app-rendered content. Live Desktop
uses ScreenCaptureKit only after a native explanation and Screen Recording
consent. It excludes the app and captured cursor, retains only the latest
in-memory frame, and labels permission denial as procedural fallback rather
than claiming real-desktop distortion.

## Trash mass and presets

Trash apparent size maps logarithmically to normalized mass using a 100 GB
reference maximum. Mass drives shadow radius, disk motion/dilation, photon
response, particle activity, and idle movement. Debug builds expose a
non-mutating simulation panel for Empty, 10 MB, 1 GB, 10 GB, 100 GB, drag,
success/failure, collapse, burst, permission denial, and quality states.

Appearance presets: Default, Gargantua, Quasar, M87-style, Blazar, Inferno,
Pure Lens, and Zen. Quality presets: Low, Medium, High, Ultra, and Original
Ghostty Match. Settings update uniform data live without recompiling shaders.

## Permissions

Ordinary Trash drag/drop requires no Accessibility or Screen Recording
permission. Only opt-in Live Desktop requests Screen Recording. The application
installs no global event tap and does not alter Finder or Dock. See
[PERMISSIONS.md](PERMISSIONS.md).

## Rendering and current verification boundary

The renderer uses local `rgba16Float` scene/HDR targets, ported geodesics,
post-lensing GPU particles, downsampled separable bloom, temporal jitter and
history with neighborhood clamping/rejection, a spatial AA fallback during
major motion, tone mapping, and a premultiplied scissored composite. Active
bounds grow with disk/effect radius and are capped by the display.

The black hole can be repositioned after disabling **Lock black-hole
position**; each display stores its own center. The diagnostics option reports
frame timing and actual local resource counts.

The Swift and Metal targets plus the unit suite are build-verified locally.
The stored cursor-optics frame is a real final-drawable readback; it verifies
the optical deformation path, but does not by itself claim pixel equivalence
with Ghostty or a particular frame budget.

## Troubleshooting

- If no visual appears, switch to Always on Top and confirm Metal is available.
- To move it, turn off **Lock black-hole position** in Settings or choose
  **Unlock Position** from the black-hole context menu, then drag the black
  hole itself; no positioning outline is displayed.
- If the pointer does not appear to distort the real desktop, enable **Live
  Desktop** under Settings → Permissions and grant Screen Recording. Without
  that opt-in, only app-owned/procedural scene pixels can be lensed.
- If a drop is rejected, verify the URL still exists and is outside Trash.
- If a move fails, the item stays outside the event horizon; use the displayed
  filesystem error to resolve access or volume issues.
- If Live Desktop is denied, enable Screen Recording in System Settings or use
  Procedural Stars / Selected Image; the app will not mislabel fallback pixels.
