# Architecture

Each display owns a full-display transparent click-through
`VisualOverlayWindow` and a 150-point `DropTargetWindow`. A dynamically sized
local `MTKView` lives inside the overlay and covers the disk, lensing support,
bloom, proxy orbit and particle envelope. The rest of the display overlay
remains transparent and does not run geodesic integration.

`DragDropView` is AppKit-based because it consumes `NSDraggingInfo`. It sends
event-driven pointer samples through explicit drop-window → screen → overlay →
local-Metal coordinate conversion and calls the Trash actor only from the
accepted release callback. It also moves the black-hole center while unlocked.
`AppState` owns persisted settings, capture/background state, errors, and
statistics.

Product background acquisition is selected-image or ScreenCaptureKit. A
procedural pattern remains available only to explicit developer diagnostics
and is not a user-facing background or automatic fallback.
`sceneAssemblyFragment` writes the chosen source together with file proxies
and fixed-buffer cursor echoes to `unifiedSceneTexture`. `blackHoleFragment`
is the sole authoritative lens/horizon/disk transform. Post-lensing GPU
particles, bloom, TAA/spatial fallback, tone mapping, and the scissored
premultiplied composite follow. Reusable textures/buffers remain local to each
renderer.

`TrashMonitor` uses a debounced filesystem source; recursive statistics run in
background and never follow symbolic links. ScreenCaptureKit excludes this app
and the cursor and keeps only the latest Metal-backed frame.
