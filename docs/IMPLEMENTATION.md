# Implementation notes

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

Use [SCRecordingOutput](https://developer.apple.com/documentation/screencapturekit/screcordingoutput) with a single [SCStream](https://developer.apple.com/documentation/screencapturekit/scstream) on macOS 15+. Apple describes the recording lifecycle and microphone controls in [Capture HDR content with ScreenCaptureKit](https://developer.apple.com/videos/play/wwdc2024/10088/). The system manages encoding, timestamp handling and file writing. The app configures four queued frames and retains no per-frame sample buffer queue.

The app checks QuickTime movie and H.264 support before starting. MOV is used consistently for the file and the container. The frame interval is 1/30 second. Width and height are fit proportionally, capped at the source dimensions, then rounded to even encoder dimensions. Each side must be at least 16 pixels. The landscape bounds are 1920 × 1080, 1280 × 720, and 854 × 480. Portrait and ultrawide images fit inside those same bounds.

Duration and file size are read from the recording output. A successful stop request starts finalization. The output delegate must signal completion before AVFoundation checks playability, duration, video dimensions, codec, and presence or absence of audio tracks. A video frame is decoded before the file receives its final name. Track count alone cannot prove an input is audible or synchronized.

The direct backend has no custom bitrate, separate-track promise, or pause control here. A custom writer would require evidence that one of those requirements justifies taking responsibility for synchronization and backpressure.

## Failure handling

Files are staged beside their intended destination with a UUID and a partial suffix. An exclusive, same-directory rename prevents replacement of an existing capture. Duplicate names gain a number. A missing custom destination triggers a prompt to choose a folder. The default directory can be created automatically.

The recording policy requires 256 MiB free at start. It checks the volume roughly every three seconds and requests a stop below 128 MiB. These are safeguards, not a guarantee of sufficient space. A missing destination or encoder error can still leave an incomplete file. Filesystems that reject exclusive renames can leave verified media at the staging path.

The app attempts a controlled stop on system sleep, display loss, an observed window close, or a disconnected microphone with no remaining default input. Window-ID polling is available from macOS 15.2. Earlier versions rely on stream callbacks. A stop during normal quit waits for finalization. Startup and finalization have watchdogs of 20 and 30 seconds, respectively. There is no duration limit during recording.

## Building and distribution

The Xcode project and scheme are checked in. After changing source membership or target settings, run `xcodegen generate` using [XcodeGen](https://github.com/yonaskolb/XcodeGen) and commit the generated project together with [project.yml](../project.yml). Ordinary builds need only Xcode. `swift scripts/Icon.swift` rebuilds smaller representations from the checked-in 1024-pixel master.

This preview uses ad hoc local signing for direct development. It runs outside the App Sandbox and declares audio input access. The Release configuration disables debug entitlement injection. No Apple signing identity or private credentials are stored in the repository. A public binary distribution would need its own signing, runtime, notarization, permission-upgrade and installation checks.
