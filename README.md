<p align="center">
  <img src="SnapShadows/Resources/Assets.xcassets/AppIcon.appiconset/SnapShadows-128@2x.png" width="112" height="112" alt="SnapShadows SP icon">
</p>
<h1 align="center">SnapShadows</h1>
<p align="center"><strong>Capture without compromise.</strong><br>Native screenshots and screen recording for macOS, by ShadowCode.</p>

SnapShadows lives in the menu bar. Select a region, a window, or a display, then save a full-resolution PNG or record an H.264 movie. Files stay in the folder you choose. The app has no account, telemetry, watermark, or recording time limit.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/screenshot-dark.png">
    <img src="docs/images/screenshot-light.png" width="330" alt="Screenshot controls with region, window and display options">
  </picture>
  &nbsp;
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/recording-dark.png">
    <img src="docs/images/recording-light.png" width="330" alt="Recording controls with resolution, system sound, microphone and pointer toggles">
  </picture>
</p>

**Developer preview · macOS 15 or later.** Recording is experimental. Short silent recordings have been tested on Apple silicon. Check your sound inputs and play back a sample before relying on a recording. See the [test report](docs/VERIFICATION.md) for coverage and open checks.

## Build and run

Use a Mac with Xcode 16 or later and the macOS 15 SDK or newer. The project uses Swift 6 and Apple frameworks. There are no external packages to install.

```sh
git clone https://github.com/ShadowfetchStudio/snapshadows.git
cd snapshadows
./scripts/build.sh
open dist/SnapShadows.app
```

Or open [SnapShadows.xcodeproj](SnapShadows.xcodeproj), select the **SnapShadows** scheme and **My Mac**, then press **⌘R**. The project uses local signing. This source preview has no notarized installer.

Look for **SP** inside four corners in the menu bar. The panel opens on first launch. The app runs without a Dock icon.

## First launch

Downloaded developer preview builds are signed but not yet notarized by Apple, so macOS blocks the first launch. They need macOS 15 or later and are universal (Apple silicon and Intel), but have only been tested on Apple silicon. Unzip, move SnapShadows.app to Applications and open it. When macOS says it can't verify the app, click **Done**, then open **System Settings → Privacy & Security** and click **Open Anyway** next to SnapShadows. After that it opens normally. Check the download first with `shasum -a 256 SnapShadows-0.1.1.zip` against SHA256SUMS on the release page. Building from source skips this step.

## Take a screenshot

1. Choose **Screenshot**, then select **No delay** or a 3, 5, or 10 second timer. The countdown starts after you confirm the target.
2. Choose what to capture. For a window, use the macOS picker. For a display, click the screen you want.
3. For a region, drag to select, then move or resize the outline. Press **Return** to confirm or **Escape** to cancel. **Space** creates a centered selection. Use the arrow keys to move it, **Option** with arrows to resize, and **Shift** for larger steps. **Tab** changes displays.
4. Copy the saved image, inspect it at actual size, share it, or reveal it in Finder. The panel also offers the last capture and a shortcut to repeat a valid region during the current session.

The default destination is `~/Pictures/SnapShadows`. Change it in **Settings → General** or from the folder menu. Automatic clipboard copying is optional. PNG resolution is independent of the recording preset.

## Record a movie

Choose **Record** and a maximum size of 1080p, 720p, or 480p. Set pointer visibility, system sound, and the default microphone before selecting your target. Both audio sources start off. The output fits inside the chosen landscape bounds without enlarging small sources. Frame delivery varies with screen activity and load, up to a target of 30 fps.

The red menu-bar indicator shows elapsed media time. Click it for file size and **Stop Recording**, right-click to stop directly, or press **⌥⇧0**. After the file is finalized and checked, the preview can play the MOV. If a save fails, keep any `.partial.mov` file identified in the error. An unfinished movie may be unplayable.

## Keyboard shortcuts

| Action | Screenshot | Record |
| --- | --- | --- |
| Region | ⌥⇧2 | ⌥⇧5 |
| Window | ⌥⇧3 | ⌥⇧7 |
| Display | ⌥⇧4 | ⌥⇧6 |

Use **⌥⇧0** to stop or cancel a pending selection. **⌘,** opens Settings while SnapShadows is active. In **Settings → Shortcuts**, change or disable bindings and resolve conflicts. Letter and number keys follow US physical key positions.

## Permissions and privacy

- The macOS picker chooses one window. Display and region capture request screen access. To review it, go to **System Settings → Privacy & Security → Screen & System Audio Recording**. Reopen the app if macOS requests it.
- Microphone access is requested only for a recording with **Mic** enabled. Review access in **Settings → Privacy**.
- Captures remain local unless you share them or choose a folder synchronized by another service. Only the latest file and region are remembered in memory. There is no background recording or capture database.

## Development

Run `./scripts/test.sh` for XCTest. On a Mac with a graphical session, `./scripts/check-capture.sh` records an animated test window with sound disabled and prints the measured output. Test media stays under `.build/Probe` unless an output directory is supplied.

Read the [implementation notes](docs/IMPLEMENTATION.md), [verification checklist](docs/VERIFICATION.md), and [original product brief](docs/brief/README.md). The roadmap includes future work such as annotation and trimming. These tools, pause, replay, and crash recovery are outside this preview.

**License** — [MIT](LICENSE).
