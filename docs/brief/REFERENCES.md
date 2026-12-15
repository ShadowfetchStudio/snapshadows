# Apple documentation starting points

Use the installed SDK and current Apple documentation to confirm exact method signatures, availability, entitlements and behavior before implementation. These links are navigation starting points, not a version-specific API verification report.

- ScreenCaptureKit: https://developer.apple.com/documentation/screencapturekit
- SCStream: https://developer.apple.com/documentation/screencapturekit/scstream
- SCStreamConfiguration: https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration
- SCContentFilter: https://developer.apple.com/documentation/screencapturekit/sccontentfilter
- SCScreenshotManager: https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager
- SCContentSharingPicker: https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker
- SCRecordingOutput: https://developer.apple.com/documentation/screencapturekit/screcordingoutput
- AVAssetWriter: https://developer.apple.com/documentation/avfoundation/avassetwriter
- AVKit: https://developer.apple.com/documentation/avkit
- SwiftUI: https://developer.apple.com/documentation/swiftui
- AppKit: https://developer.apple.com/documentation/appkit
- Human Interface Guidelines: https://developer.apple.com/design/human-interface-guidelines/
- Vision: https://developer.apple.com/documentation/vision
- Apple notarization: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution

## Unresolved choices
- Confirm supported video containers/codecs and audio combination behavior with the selected writer.
- Determine whether reliable pause and advanced recovery require custom writing.
- Confirm capture UI exclusion behavior for display, window, and region captures.
- Confirm best orientation-specific output policy for portrait recordings.
- Determine signing/distribution strategy and choose MIT or GPLv3 with the project owner.
- Test real hardware before claiming 1080p60, long-session performance or specific platform compatibility.

This bundle expands the brainstorming discussion with explicit MVP boundaries and risk controls; it does not include compiled source code or tested features.
