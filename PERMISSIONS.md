# Permissions

Trash drag/drop and monitoring use public `FileManager` and AppKit APIs. No
Accessibility permission, event tap, Finder injection, Dock modification,
AppleScript, shell deletion, or elevated privilege is used.

Live Desktop is optional and is the only feature that requests Screen
Recording. Before the system request, the app explains that capture:

- covers only the selected display and is cropped to local active UVs before
  expensive lensing;
- excludes the application’s own process/windows and disables captured cursor
  output;
- retains only the latest valid frame in a `CVMetalTexture` bridge;
- is processed locally, never saved, and never uploaded.

The UI reports **Active** only after receiving a complete ScreenCaptureKit
frame. Denial, missing frames, or stream failure clears the texture and uses
procedural fallback without claiming that real desktop pixels are distorted.
Selected Image and Procedural Stars require no Screen Recording access.
