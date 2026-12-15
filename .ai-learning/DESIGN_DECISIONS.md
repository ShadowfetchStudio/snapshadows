# Design decisions

- **Never delete user media.** Failed or interrupted captures keep their `.partial` file and the error offers Show in Finder. Cycle 1 added a panel notice that lists leftover staged files from earlier sessions; it only reveals them, never removes them.
- **Menu-bar accessory app** with native NSPopover, SF Symbols, system fonts, Settings window; no Dock icon.
- **Audio inputs default off**; microphone permission is requested only when a recording asks for it.
- **Only the latest capture is remembered, in memory.** No history database.
- **One fixed landscape bounding box per preset** (1920×1080, 1280×720, 854×480), never upscaled, even dimensions, minimum 16 px.

## Cycle 2 UI audit (2026-12-15): gap → fix → verified how

- [x] Status item was a custom drawn "SP" mark → SF Symbol per state (`camera.viewfinder`, `timer`, red `record.circle` + monospaced elapsed time, `arrow.down.circle` while saving), dimmed while busy → `testStatusItemSymbolsExistAndReflectTheState`; not seen in the live menu bar this cycle.
- [x] Popover used hard-coded font sizes → text styles only (`.headline`, `.body`, `.subheadline`, `.callout`, `.largeTitle` for the timer with `.monospacedDigit()`) → grep finds no `.system(size:)`; renders reviewed.
- [x] No quick review after capture (full 840×584 window opened) → floating thumbnail card with Copy, Save/Show in Finder, Move to Trash, drag, close; full window kept as an option and one click away → renders `quick-preview-*`, model/storage tests; live interaction NOT verified.
- [x] Copy vs save was a single toggle → After capture: Save / Save + Copy / Clipboard (copy only, saved later) → `testClipboardOnlyScreenshotStaysOutOfTheFolderUntilSaved`.
- [x] No way to find earlier captures → Recent list in the panel + File → Open Recent → `testRecentCapturesListTaggedAndLegacyFilesNewestFirst`, `popover-history-*` renders.
- [x] Permission setup was one link to Settings → onboarding card with "why", request-once, denied state with "Open System Settings" (exact `Privacy_ScreenCapture` pane) and "Check Again" → renders; denial flow on a fresh Mac NOT verified.
- [x] Accessory app menu had only About/Panel/Settings/Close/Quit (no Edit menu, so ⌘C/⌘V failed in text fields) → SnapShadows, File (⌘N, ⌘O, Open Recent, ⌘W), Edit, Capture (with live shortcuts), Window, Help → built and launched; menus not clicked through.
- [x] Settings lacked format, naming, preview style, frame rate, native size, click highlighting → added to General / Recording as grouped Forms with footers → renders `settings-*`.
- [x] Shortcut conflicts showed only an icon → tooltip/VoiceOver text names the other action or says another app owns it → `testDuplicateShortcutNamesTheOtherAction`.
- [x] Preview window had no delete and no save for unsaved shots → Move to Trash (⌘⌫, `confirmationDialog`, Trash only) and Save (⌘S); subtitle shows folder or "Not saved".
- [x] Decorative symbols inside menu labels were read by VoiceOver ("download", "move") → `.accessibilityHidden(true)` → `testKeyControlsHaveAccessibilityLabels` walks the live AX tree of the panel and asserts zero unlabeled buttons.
- [x] Increase Contrast never rendered → InterfaceTests render light, dark, light-contrast and dark-contrast.
- [ ] Settings stay an AppKit `NSWindow` with a preference-style `NSToolbar` rather than a SwiftUI `Settings` scene. Reason: the app uses an AppKit entry point and `NSStatusItem`/`NSPopover`; the preference toolbar is what a `Settings` `TabView` renders on macOS. Kept deliberately.
- [ ] Shortcut editing stays two pickers (modifier set + key) instead of a key recorder. Works with Full Keyboard Access; a recorder is backlog.

Other decisions this cycle:
- **Move to Trash, never delete.** User-initiated delete always uses `FileManager.trashItem` and asks first in both the card and the window. Clipboard-only temporary files are removed only after a successful Save copied them into the folder; staged `.partial` files are never removed (AGENTS rule), even when adopt fails.
- **Recent captures need no database.** A one-byte xattr marks files SnapShadows saved; 0.1 files are recognized by name.
- **Liquid Glass only for the floating card** on macOS 26+, with `.regularMaterial` + separator stroke on macOS 15. Buttons inside are `.bordered`, never glass on glass.
- **Native resolution caps at 4096 × 2304**, the largest H.264 frame (level 5.1/5.2 macroblock limit); larger sources scale down.
