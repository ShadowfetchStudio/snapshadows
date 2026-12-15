# UI and design specification

## Native Apple feel, original visual design
Make the experience feel at home on macOS, not an exact copy of any proprietary tool. Use system typography, SF Symbols, native materials, toolbar styles, menus, sheets, controls, selection behavior and settings conventions. Prefer SwiftUI, bridge AppKit only where required. Support light/dark and accessibility appearances, keyboard focus, VoiceOver labels, reduced motion, Dynamic Type where applicable, high contrast and system accent colors. Avoid decorative text, cards for everything, forced dark mode, custom title bars and unnecessary animation.

Brand: graphite and silver, system neutrals, red recording indicator; sparse color elsewhere. Icon concept: rounded-square graphite field, four silver capture corners and central red recording/lens dot. Create original icon artwork later; monochrome template variant for the menu bar. Tagline: Capture without compromise. Do not copy Apple logos or another application's icon.

## Surface 1: Menu bar
Primary interface is an NSStatusItem or MenuBarExtra. No always-present dashboard or Dock icon when operating as a utility; make editor/settings windows discoverable and focus correctly.

Example organization (shortcuts proposed; editable and conflict-checked):
```
SnapShadows
────────────────────────
Capture Region       ⌥⇧2
Capture Window       ⌥⇧3
Capture Display      ⌥⇧4
────────────────────────
Record Region        ⌥⇧5
Record Window
Record Display       ⌥⇧6
────────────────────────
Capture History
Settings…            ⌘,
Quit SnapShadows
```
Show recording status and stop action while recording. Do not let a second capture race an active recording. Show disabled actions with useful explanation.

## Surface 2: Capture selection
Lightweight display-aware overlay with dimmed outside area and crisp visible selection border/handles. Report selected pixel dimensions; support drag to select, resize, move, keyboard nudging and Escape cancellation. Support selecting one window/display via the native content picker where practical. Begin with one display per region; add cross-display region capture only if explicitly designed and tested. Handle negative display origins and different pixel scales. Never capture overlay chrome or stale selection.

## Surface 3: Floating capture toolbar
Original compact floating panel, near selection without obstructing it; native controls for:
- Screenshot vs video.
- Display vs window vs region.
- Video-only options: resolution (1080/720/480), FPS (24/30/60 once supported), microphone, system sound, cursor.
- Primary action: Capture or Record. Cancel with Escape.
Use countdown if selected; hide selection UI before recording. Show a short, actionable permission or configuration error.

## Surface 4: Active recording controller
Compact unobtrusive floating controller and menu-bar indicator. Example:
```
● 00:14:32   Mic level ▂▄▆   Pause   ■ Stop
 1080p · 30 FPS · 1.24 GB
```
Red is reserved for active capture/stop. Show actual elapsed media time, bytes written (or clearly labeled estimate), frame-rate setting and audio meter. Pause is exposed only when backend supports it correctly. UI must be excluded from capture using supported content filtering or hidden when necessary. If exclusion cannot be guaranteed, explain the limitation and use menu bar controls. Keep Stop available even during errors/finalization; prevent repeated stop triggers. Never claim recording succeeded until file completion is confirmed.

## Surface 5: Screenshot thumbnail/editor
Native window, centered canvas on neutral background, zoom and fit-to-window. Toolbar with select, crop, arrow, shape, text, pen, highlight, blur/redaction, undo and redo. Inspector only when required for selected annotation properties. Show dimensions and file format. Clear Copy, Save, Save As and Share actions. Use native save panel. Handle unsaved edits on close. Editing tools are added after reliable captures.

## Surface 6: Video preview
AVKit-based player with native playback, duration, resolution, audio details. Finder reveal, share and optional start/end trim handles without a full video editing timeline. Export creates a new file; original remains unless the user explicitly deletes it.

## Surface 7: Capture history
Native window with grid/list toggle, search, thumbnail previews, video play overlay, file metadata, favorites and accessible context menus. Open in editor/player, copy image, Quick Look, drag media to other apps, Finder reveal. Missing file entry can be removed or relinked.

## Surface 8: Settings
Use native settings sections, e.g. General, Capture, Recording, Shortcuts, Storage, Advanced.
- Launch at login opt-in; appearance follows system.
- Save location, filename pattern, screenshot format, clipboard and thumbnail behavior.
- Default resolution/FPS/codec, audio settings and countdown.
- Editable global shortcuts; restore defaults.
- Permissions status and instructions; no repetitive permission prompts.
- Diagnostics export on explicit request; avoid sensitive media or window titles in logs.

## Interaction states
Idle → selecting → ready/countdown → capturing/recording → stopping/finalizing → saved/preview.
Errors must show actionable recovery and a clear return to idle. Keep UI state synchronized across status menu, controller and app windows. Verify transient overlays are released and do not steal focus.
