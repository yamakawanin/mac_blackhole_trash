# Shader comparison procedure

No comparison image is fabricated or presented as measured output.

To capture the reference:

1. Build Ghostty 1.3+ or use a release that supports custom shaders.
2. Configure `ghostty-blackhole/blackhole.glsl` as the custom shader.
3. Use a 1024×1024 Ghostty surface, a solid-black terminal background, and
   `MODE_DEMO`; capture the Inferno, Gargantua, M87, and Pure Lens slots.
4. Record Ghostty version, display colour profile, scale factor, shader commit,
   and capture time in the filename sidecar.

To capture the port:

1. Build BlackHole Trash in Release.
2. Select **Procedural stars**, **Original Ghostty Match**, and the matching
   appearance preset.
3. Set demo mass to 100%, place the active local target at 1024×1024, and
   capture the diagnostics overlay separately.
4. Compare silhouette radius, photon-ring position, disk crossings,
   approaching/receding brightness, star arcs, and far/near handoff.

Expected files are `reference-<preset>.png`, `metal-<preset>.png`, and
`comparison-<preset>.md`. They remain intentionally absent until real captures
are produced.

