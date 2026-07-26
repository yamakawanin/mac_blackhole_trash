# Drag and drop

The state progression is `idle → detected → hovering → magnetic range → drop
zone → dropAccepted → movingToTrash → consuming → completed`, with explicit
cancelled and failed states.

Before `performDragOperation`, the implementation changes visual state only.
It never hides/moves the pointer and never touches candidate URLs. After AppKit
accepts release inside the 62-point drop radius, URLs are standardized and
validated, metadata is retained, and `FileManager.trashItem` runs per item.
Only successful results become cached-icon consumption proxies. Up to 12
detailed proxies are staggered; larger selections retain total count and use a
bounded grouped stream. Each proxy curves, accelerates, stretches, redshifts,
is lensed by the same black-hole pass, and disappears behind the shared
horizon within 0.8–1.0 seconds.

Failed items use the pre-operation icon snapshot for a short outward ejection.
They never cross the horizon, and the real per-item filesystem error remains
visible. Mixed results run successful consumption first, then failed-item
ejection, so the cached texture array never misrepresents an item.

Finder retains the authoritative drag image before release. The app renders
only a low-opacity subordinate proxy with at most 4% stretch and roughly five
points of visual pull. Leaving or cancelling immediately clears it.

With position lock disabled, ordinary mouse dragging on the circular target
moves the synchronized drop target, local Metal bounds, diagnostics, capture
crop, and saved per-display center. This gesture does not affect Finder drag
transactions. Unlocking does not add any visible positioning ring. The window
accepts mouse-moved and mouse-entered events, so ordinary pointer movement
updates the renderer's shared gravitational influence even when no Finder drag
is active.
