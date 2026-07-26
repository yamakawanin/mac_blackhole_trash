# BlackHole Trash

BlackHole Trash is a native macOS 14+ menu-bar utility and transparent desktop
Trash target. Its Metal renderer is ported and adapted from
[ghostty-blackhole](https://github.com/s0xDk/ghostty-blackhole), including the
Schwarzschild geodesic tracer, disk crossings, relativistic disk lighting,
weak-field handoff, and procedural sky. It is not merely “inspired by” that
renderer; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

> Screenshot status: real source/Metal captures have not yet been produced.
> Reproducible instructions are in
> `Documentation/ShaderComparisons/README.md`; no placeholder is presented as
> a real capture.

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
adding a visible border or ring. Move the pointer across the black hole to
update its app-owned cursor echo; pointer hover does not resize the black hole
or change lens strength.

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

The procedural background, selected image or opt-in live desktop, successful
drop proxies, failed-item ejection proxies, and app-owned arrow afterimage are
assembled into one local HDR scene texture. The ported
geodesic/lensing/horizon pass samples that texture, so those elements share one
centre, mass, influence falloff, critical region, and horizon occlusion.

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

Real source-versus-port screenshots and hardware performance profiling are
still not available, so no visual-equivalence or frame-budget claim is made.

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
