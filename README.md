<p align="center">
  <img src="SnapShadows/Resources/Assets.xcassets/AppIcon.appiconset/SnapShadows-128@2x.png" width="112" height="112" alt="SnapShadows SP icon">
</p>
<h1 align="center">SnapShadows</h1>

**0.3.1 build 17** · [Round 13 comparison and tests](.ai-learning/CRUCIBLE_2026-12-17_R13.md). Certification remains blocked. Existing downloads are unchanged.

**Audio progress** · An exclamation mark beside the timer means neither recorded time nor file size has increased for 12 seconds. Open the menu and check the source. You can stop and review the file. The warning clears when either measure increases. A progressing timer does not rule out frozen video.

**Recording check** · Build 17 saved a 30-minute test window with a synchronized tone. It averaged 28.61 fps at the 30 fps setting. The longest frame interval was 80 ms. Microphone input and other applications remain unverified. [Measurements and limits](.ai-learning/CRUCIBLE_2026-12-17_R13.md).

Build 12 saved a full 30-minute silent movie, but a moving-window test showed pauses up to 4.21 seconds. With audio enabled, macOS still handles recording and low startup-disk space can stop it early; SnapShadows now warns when that happens and keeps what was recorded. Keep free space on both volumes and check playback. If the capture connection drops, the silent recorder can reconnect once to the same selection and warns about possible gaps. Hiding the app or window you are recording pauses the picture instead of ending the recording. See [capture results and limitations](.ai-learning/CRUCIBLE_2026-12-17_R12.md).

<p align="center"><strong>Capture without compromise.</strong><br>Native screenshots and screen recording for macOS, by ShadowCode.</p>

SnapShadows lives in the menu bar. Select a region, a window, or a display, then save a full-resolution screenshot (PNG, JPEG or HEIC), copy it to the clipboard, or record an H.264 movie at up to 60 fps. A small floating preview lets you copy, save, reveal or trash each capture right away, and recent captures are one click away in the panel. Files stay in the folder you choose. The app has no account, telemetry, watermark, or recording time limit.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/screenshot-dark.png">
    <img src="docs/images/screenshot-light.png" width="330" alt="Screenshot controls with region, window and display options">
  </picture>
  &nbsp;
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/recording-dark.png">
    <img src="docs/images/recording-light.png" width="330" alt="Recording controls with resolution, frame rate, system sound, microphone and pointer toggles">
  </picture>
</p>

**Developer preview 0.3.1 · macOS 15 or later.** Recording is experimental. Earlier tests with the system writer on Apple silicon recorded 60 minutes at 1080p and 30 minutes at 4K with the 60 fps setting (about 55 fps on a 100 Hz display) and decoded every frame. In those tests the frame rate dropped while nobody had used the Mac for more than 5 minutes. Check your sound inputs and play back a sample before relying on a recording. See the [test report](docs/VERIFICATION.md) and the [Crucible Round 2 review](.ai-learning/CRUCIBLE_2026-12-16_R2.md) for coverage and open checks.

[Download 0.3.1](https://github.com/ShadowfetchStudio/snapshadows/releases/tag/v0.3.1) · [Changelog](CHANGELOG.md) · [Crucible Round 2 review](.ai-learning/CRUCIBLE_2026-12-16_R2.md) · [Before and after](docs/DESIGN_REVIEW.md)

The download is signed for development and not notarized, so macOS may block the first launch. See [First launch](#first-launch).

## What's new in 0.3.1

- **One-click recovery** for playable `.partial.mov` recordings left by an interrupted session, right from the capture panel (unplayable files stay untouched).
- **Idle-sleep prevention** keeps your Mac and display awake while a recording is active.
- **Recent Captures** now finds tagged captures in busy folders behind more than 400 unrelated files (up to 5,000 candidates within a 150 ms budget).
- **Safer file operations and overlay refinements:** serialized Save/Trash actions per file, `Space` during a region drag stays in adjust mode instead of auto-capturing on mouse-up, single live shortcut bar in the preview window, live Reduce Motion popover updates, and clearer VoiceOver labels.

See the [changelog](CHANGELOG.md) for the full list.

## Build and run

The app runs on macOS 15 or later. Building it needs Xcode with the macOS 26 SDK or newer, because the floating preview uses Liquid Glass on macOS 26 and later; 0.3.1 was built and tested with Xcode 27.1. The project uses Swift 6 and Apple frameworks. There are no external packages to install.

```sh
git clone https://github.com/ShadowfetchStudio/snapshadows.git
cd snapshadows
./scripts/build.sh
open dist/SnapShadows.app
```

To keep the latest build in Applications (and the Dock icon valid across updates), run `./scripts/install.sh`. It builds Release, signs with your Apple Development identity when one is in the keychain (ad hoc otherwise), verifies the signature and swaps `/Applications/SnapShadows.app` in place. It refuses to replace a copy that is running unless you pass `--force`, and `INSTALL_DIR=/some/folder` installs elsewhere. It never touches captures or settings.

Or open [SnapShadows.xcodeproj](SnapShadows.xcodeproj), select the **SnapShadows** scheme and **My Mac**, then press **⌘R**. The project uses local signing. This source preview has no notarized installer.

Look for the camera viewfinder icon in the menu bar. It turns red with the elapsed time while recording. The panel opens on first launch. The app runs without a Dock icon.

## First launch

The download needs macOS 15 or later. It is a universal build (Apple silicon and Intel) but has only been tested on Apple silicon.

1. From the [release page](https://github.com/ShadowfetchStudio/snapshadows/releases/latest), download `SnapShadows-<version>.zip` and `SHA256SUMS` into the same folder. In Terminal, in that folder, run `shasum -a 256 -c SHA256SUMS`. It should print `SnapShadows-<version>.zip: OK`.
2. Unzip, move SnapShadows.app to Applications and open it.
3. The app is signed for development (Apple Development, team MJ53Q33F9P) and is **not notarized** by Apple, so Gatekeeper may block it on other Macs. When macOS says it can't verify the app, click **Done**, then open **System Settings → Privacy & Security** and click **Open Anyway** next to SnapShadows. After that it opens normally. Control-click → **Open** no longer skips this check on macOS 15 and later, so use **Open Anyway**.

Building from source skips these steps.

On first launch the panel explains screen access. Click **Allow…** and macOS asks once. If access is off, **Open System Settings** goes straight to **Privacy & Security → Screen & System Audio Recording**; turn on SnapShadows and click **Check Again**. Window capture uses the macOS picker and works without this permission.

## Take a screenshot

1. Choose **Screenshot**, then select **No delay** or a 3, 5, or 10 second timer. The countdown starts after you confirm the target.
2. Choose what to capture. For a window, use the macOS picker. For a display, click the screen you want.
3. For a region, drag across the area. The screenshot is taken when you release the mouse. To adjust first, hold **Shift** while dragging: the outline stays so you can move or resize it, then press **Return** or click **Capture**. **Escape** cancels. **Space** creates a centered selection. Use the arrow keys to move it, **Option** with arrows to resize, and **Shift** for larger steps. **Tab** changes displays. Turn off **Capture when I release the mouse** in **Settings → General** to always confirm. Recording regions always wait for **Record**.
4. A floating preview appears in the corner: **Copy**, **Show in Finder** (or **Save** for a clipboard-only shot), **Move to Trash**, or drag it into another app. Click it to open the full preview window. It hides by itself after a few seconds unless you hover, focus a control or confirm a Trash action; Escape or the close button dismisses it.

Choose what happens after a screenshot in the panel or **Settings → General**: **Save**, **Save + Copy**, or **Clipboard** only. Clipboard-only shots are not written to your folder until you click **Save**. Recordings are always saved.

The default destination is `~/Pictures/SnapShadows`. Change it in **Settings → General** or from the folder menu. Settings also choose the screenshot format (PNG, JPEG, HEIC), the file name pattern (`{type} {date} at {time}` by default; `{target}` adds Region, Window or Display), and the preview style (floating thumbnail, preview window, or none). Screenshot resolution is independent of the recording settings.

## Save, copy or share a crop

Open a screenshot from the floating preview or Recent. Drag across the fitted image, or press **⌘K** for a centered starting selection. Drag inside a selection to move it, drag a handle to resize, or drag outside to start again. Arrow keys move it. Hold **Option** to resize or **Shift** for ten-pixel steps. Choose **Save Crop** (⌘S) for a separate PNG in your capture folder. **Show in Finder** reveals it. Choose **Copy Crop** (⌘C) or **Share Crop** to export only the selected pixels as PNG. Done or Escape returns to the original.

The original stays intact. If you enabled automatic copying, the full screenshot can already be on your clipboard. Sharing a crop does not clear it. See the [engineering review](docs/ENGINEERING-0.2.3.md) and [workflow review](.ai-learning/PRODUCT_EXCELLENCE.md).

![Crop selection with resize handles and export options](docs/images/crop-023-dark.png)

## Find past captures

The panel lists your most recent captures; click one to open it, or **Show All** to open the folder. **File → Open Recent** in the menu bar does the same while SnapShadows is active. Recent captures are found by a small file tag that SnapShadows adds, so renamed patterns still appear.

## Record a movie

Choose **Record**, a resolution (Native up to 4096 × 2304, 1080p, 720p or 480p) and 30 or 60 fps. Set pointer visibility, click highlighting, system sound and the default microphone before selecting your target. Both audio sources start off. The output fits inside the chosen size without enlarging small sources. Frames arrive when the screen changes, so a still screen records fewer frames; with constant motion the live probe measured about 29 fps at 30 and, for recordings without audio, 60.0 fps at 60 on a 100 Hz display, where frames can only land on 10 ms refresh boundaries. Recordings with audio still reach about 55 fps at 60.

The red menu-bar indicator shows elapsed media time. Click it for file size and **Stop Recording**, right-click to stop directly, or press **⌥⇧0**. Quitting, sleep, low disk space (under 128 MB free), a closed window or a disconnected display stop the recording and save what was captured; macOS itself may also end a recording when the startup disk is nearly full, and SnapShadows then saves what was recorded and says why. If the save folder's drive is disconnected, the recording stops and its unfinished file stays on that drive, usually unplayable. During shutdown or log out SnapShadows saves without asking. After the file is finalized and checked, the preview can play the MOV. If a save fails, keep any `.partial.mov` file identified in the error. An unfinished movie may be unplayable. If SnapShadows quits unexpectedly while recording, macOS may still finish the file (it did in a force-quit test); the panel lists it as unfinished, and you can open it in QuickTime Player to check.

## Keyboard shortcuts

| Action | Screenshot | Record |
| --- | --- | --- |
| Region | ⌥⇧2 | ⌥⇧5 |
| Window | ⌥⇧3 | ⌥⇧7 |
| Display | ⌥⇧4 | ⌥⇧6 |

Use **⌥⇧0** to stop or cancel a pending selection. In **Settings → Shortcuts**, change or disable bindings; a warning names the other action or says another app already uses the combination. Letter and number keys follow US physical key positions.

While SnapShadows is active (panel, settings or preview open):

| Action | Keys |
| --- | --- |
| Capture panel | ⌘N |
| Open capture folder | ⌘O |
| Settings | ⌘, |
| Copy image (preview) | ⌘C |
| Start a crop in the screenshot preview | ⌘K |
| Save the selected crop or save a temporary original outside crop mode | ⌘S |
| Copy selection while cropping | ⌘C |
| Finish cropping | Esc |
| Show in Finder (preview) | ⌘R |
| Move to Trash (preview, asks first) | ⌘⌫ |
| Actual size / fit (preview) | ⌘1 |
| Close window | ⌘W |
| Dismiss panel or floating preview | Esc |

## Permissions and privacy

- The macOS picker chooses one window. Display and region capture request screen access. To review it, go to **System Settings → Privacy & Security → Screen & System Audio Recording**. Reopen the app if macOS requests it.
- Microphone access is requested only for a recording with **Mic** enabled. Review access in **Settings → Privacy**.
- Captures remain local unless you share them or choose a folder synchronized by another service. Recent captures are read from the save folder; there is no capture database. Saved files carry one extended attribute (`studio.shadowfetch.snapshadows.capture`) so they can be listed. Clipboard-only screenshots use a temporary file on disk. Save moves the file to your folder. Otherwise it can remain until macOS clears it. Move to Trash always uses the Finder Trash, so you can put a file back.

## Development

Run `./scripts/test.sh` for XCTest. GitHub Actions (`.github/workflows/ci.yml`) runs the same script and the Release build (`./scripts/build.sh`, warnings are errors) on every push and pull request. Add `TEST_RUNNER_SNAP_RENDER_DIR=/some/folder` to export the interface renders from XCTest attachments with Python 3 and Xcode’s xcresulttool (light, dark, Increase Contrast) as PNG files. On a Mac with a graphical session, `./scripts/check-capture.sh` records an animated test window with sound disabled at every resolution, 30 and 60 fps, and prints the measured output; set `PROBE_LONG_SECONDS=60` to add a longer 1080p run. Test media stays under `.build/Probe` unless an output directory is supplied. `scripts/endurance-recording.sh` records a hidden window of its own for as long as you set (no screen-recording permission involved) and decodes every frame to count drops; see the [verification notes](docs/VERIFICATION.md). Set `SNAPSHADOWS_LAUNCH_LOG=1` to print launch timing to standard error.

Read the [implementation notes](docs/IMPLEMENTATION.md), [verification checklist](docs/VERIFICATION.md), and [original product brief](docs/brief/README.md). The roadmap includes future work such as annotation and trimming. These tools, pause and replay are outside this preview.

**License** — [MIT](LICENSE).

## Continuous quality review

[Testing history and next experiments](.ai-learning/LEARNING_LOOP.md) · [Round 12 findings](.ai-learning/CRUCIBLE_2026-12-17_R12.md). Run `python3 -B .ai-learning/loop.py` to review open risks before contributing.
