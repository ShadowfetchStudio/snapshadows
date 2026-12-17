# Implementation notes

## Gap warning in build 14

ScreenCaptureKit sends idle callbacks without an image while captured content is unchanged. The silent recorder writes no frame for them but records their timestamps. The gap warning needs sustained motion on both sides of a pause and at least half a second with no callback of any status. A deliberately still window therefore does not trigger it. A stalled service without a disconnect is reported only when motion resumes, and the recorder does not restart the stream.

## Menu and recording recovery in build 13

A nonactivating AppKit panel follows the status item on its own screen. While visible it listens for outside mouse presses to dismiss. No outside keystrokes or click details are recorded. Local Escape cancels a cancellable operation or closes the panel. The status item still supports right-click Stop.

At 60 fps the silent recorder asks for frames every 1/120 s and keeps them on an even 60 fps grid, because frames can only land on display refreshes. A hidden or minimized source sends one suspended status and then nothing; the stall check waits for it, and only a window missing from the full window list counts as closed. After a silent capture connection interruption, the recorder permits one restart for the same target. A successful restart must deliver a written frame within eight seconds. On failure the movie ends at the disconnect, preserving still footage before it. A pause between sustained bursts of frames can also prompt a review warning. Audio recordings use a separate system writer.

## Capture ownership

[AppDelegate](../SnapShadows/App/AppDelegate.swift) owns the accessory app, status item, settings, and preview windows. SwiftUI presents native controls through AppKit hosts. The **SP** monogram distinguishes SnapShadows from the other Shadow series apps. The app icon uses a matching metallic monitor and the status item uses an original monochrome SP template.

[CaptureCoordinator](../SnapShadows/Core/Capture/CaptureCoordinator.swift) accepts one immutable request at a time. The main actor serializes the lifecycle, with a UUID per request. Late callbacks from a different session cannot change the current state. The cancellation path releases overlays and picker observers. Stop during encoder startup is queued and issued once when the stream is ready.

The app owns a single last-capture reference. It keeps no persistent capture history and never removes saved media. Settings use local defaults, including the chosen directory, shortcut configuration, and audio preferences.

## Selecting content

- The [system picker](https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker) restricts selection to one window. SnapShadows excludes its own bundle and keeps the picker active for the selected session. The app allows macOS to authorize that selection.
- Display and region modes require screen access. An AppKit panel per screen keeps a drag on that display. The selected rectangle is clipped in AppKit coordinates, flipped into top-left display-local points, and aligned to backing-pixel boundaries. A repeat requires the same display ID, point size, and scale.
- The [content filter](https://developer.apple.com/documentation/screencapturekit/sccontentfilter) supplies the point-to-pixel scale and content bounds. Display filters exclude the SnapShadows process. Panels are dismissed before acquisition. A full-display recording can still show system menu-bar indicators. Protected content follows macOS restrictions.
- [SCScreenshotManager](https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager) returns a CGImage. The app checks pixel dimensions and encodes a PNG with ImageIO. Display scaling never depends on the movie preset.

## Recording decision

A single [SCStream](https://developer.apple.com/documentation/screencapturekit/scstream) supplies the selected target. The writer depends on the audio switches at startup.

- With both audio switches off, a serial stream output feeds complete frames with increasing timestamps into an AVAssetWriter H.264 input. The app skips frames when the input is busy. It retains one recent frame so a stationary window can end with a video sample near Stop. The movie is staged in the selected folder with a five-second fragment interval. An abrupt exit can still lose the current fragment or leave an unreadable file.
- With either audio switch on, [SCRecordingOutput](https://developer.apple.com/documentation/screencapturekit/screcordingoutput) handles encoding, timestamps and sound. The startup volume can still interrupt this path when the save folder is on another volume. If the system writer finishes without a Stop request, the recorder keeps the file and warns, naming the stream's own error when it arrives within 750 ms. Apple's [capture session](https://developer.apple.com/videos/play/wwdc2024/10088/) describes microphone controls.

Both writers use QuickTime MOV and H.264. The requested interval follows the selected 30 or 60 fps setting. Actual cadence depends on source changes and system pressure. The output fits the chosen preset and source dimensions.

For silent movies the live clock advances even while a window is static. File size is sampled as frames arrive and can lag while the writer buffers. For movies with audio, progress comes from the system recording output. The app waits for finalization and inspects the saved movie before publication. Track count alone cannot establish audibility or synchronization.

Run `PROBE_STATIC=1 scripts/check-capture.sh PATH` against an empty test folder to check the final decoded timestamp of a stationary window. Run `PROBE_LONG_SECONDS=1800 scripts/check-capture.sh PATH` separately for motion and gaps. These probes only target a generated window and use no audio.

## Failure handling

A running silent stream can reconnect once for `failedApplicationConnectionInterrupted`. The replacement reuses the existing content filter and configuration and continues the writer timeline. Callbacks from the obsolete stream are ignored. A Stop during restart waits for startup or the eight-second fallback. A successful reconnect leaves a warning so the user can review the movie. User cancellation, system stop, permission denial and unrelated errors cannot initiate a reconnect.

Repeated cleanup must leave populated media intact. An empty writer can be cancelled. If recording times out after a frame, the writer tries to finish asynchronously in the staging folder. A late callback cannot publish that partial as a completed take. Recovery still depends on the available disk space and the surviving fragments.

Files are staged beside their intended destination with a UUID and a partial suffix. An exclusive, same-directory rename prevents replacement of an existing capture. Duplicate names gain a number. A missing custom destination triggers a prompt to choose a folder. The default directory can be created automatically.

The recording policy requires 256 MiB free at start. It checks the volume roughly every three seconds and requests a stop below 128 MiB. These are safeguards, not a guarantee of sufficient space. A missing destination or encoder error can still leave an incomplete file. Filesystems that reject exclusive renames can leave verified media at the staging path.

The app attempts a controlled stop on system sleep, display loss, an observed window close, or a disconnected microphone with no remaining default input. Window-ID polling is available from macOS 15.2. Earlier versions rely on stream callbacks. A stop during normal quit waits for finalization. Startup and finalization have watchdogs of 20 and 30 seconds, respectively. There is no duration limit during recording.

## Building and distribution

The Xcode project and scheme are checked in. After changing source membership or target settings, run `xcodegen generate` using [XcodeGen](https://github.com/yonaskolb/XcodeGen) and commit the generated project together with [project.yml](../project.yml). Ordinary builds need only Xcode. `swift scripts/Icon.swift` rebuilds smaller representations from the checked-in 1024-pixel master.

This preview uses ad hoc local signing for direct development. It runs outside the App Sandbox and declares audio input access. The Release configuration disables debug entitlement injection. No Apple signing identity or private credentials are stored in the repository. A public binary distribution would need its own signing, runtime, notarization, permission-upgrade and installation checks.
