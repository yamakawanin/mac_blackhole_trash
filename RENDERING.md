# Rendering

Current order:

1. acquire procedural, selected-image, or latest ScreenCaptureKit background;
2. assemble background, bounded cached-icon proxies, and cached-mask cursor
   echoes into the reusable local `rgba16Float` scene target;
3. run the ported black-hole pass, sampling only that unified target;
4. update/render post-lensing Hawking particles into the HDR result;
5. extract highlights and apply downsampled horizontal/vertical bloom;
6. resolve temporal jitter/history with neighborhood clamping and rejection,
   or spatial AA during major motion;
7. copy resolved history, tone-map, and premultiplied-alpha composite through
   an explicit scissor into the transparent drawable;
8. let WindowServer compose the real system pointer later.

`geodesicSteps` is a runtime limit inside a 96-step static Metal loop. The
source default 48 is retained by High and Original Ghostty Match. Influence
uses a compact quintic falloff with zero edge slope. Every square root,
normalization, integration radius, and projection denominator has a guard.

History resets on resize, active-bound change, repositioning, settings change,
capture activation, consumption, ejection, and collapse. The particle buffer
is GPU-updated and bounded to 2048 entries; a second point per particle forms a
short optional trail and Reduce Motion suppresses trails and limits activity.

Scheduling targets 15–30 FPS idle, 60 FPS for interaction and animation, and
up to 120 FPS for Ultra on a capable display. Measured GPU time drives ordered
degradation of bloom, particles, render scale, geodesic steps, then frame rate.
These are control policies, not a claim that a frame budget has been achieved
on real hardware.
