# SnapShadows 0.2.1 interface review

Compared the original 0.2.0 build at afb3c94 with 0.2.1 build 4 on Apple silicon. These are design judgments on a ten-point scale. They reflect how easily someone can choose an action, understand its result and recover from a mistake. No eight-hour usability study was performed.

| Perspective | Before | After | What changed |
| --- | ---: | ---: | --- |
| First capture | 6.5 | 8.5 | The permission card now names the two targets that need access. Window stays available. Allow is the only prominent button here. |
| Frequent use | 7 | 9 | Three 40-point targets replace repeated verbs and hints. Shortcuts stay aligned. The panel is 40 points shorter in screenshot mode. |
| Keyboard and accessibility | 6 | 8 | Full action names remain available to assistive technology. Return no longer defaults to Trash. Hover outlines follow contrast preferences. Live VoiceOver testing remains open. |
| Native Mac fit | 7 | 8.5 | Neutral SF Symbols, system accent, standard menu buttons, grouped forms and adaptive preview actions. The SP icon stays unchanged. |

## Same workflow, before and after

These are XCTest host renders with synthetic data. The preview comparison uses the material fallback so controls remain visible offscreen. Active system tint and glass can differ in a live window.

| 0.2.0 | 0.2.1 |
| --- | --- |
| ![Previous screenshot panel](images/before-popover-screenshot-light.png) | ![Screenshot panel](images/screenshot-light.png) |
| ![Previous recording panel](images/before-popover-recording-dark.png) | ![Recording panel](images/recording-dark.png) |
| ![Previous quick preview](images/before-quick-preview-material-light.png) | ![Quick preview](images/quick-preview-material-light.png) |
| ![Previous shortcuts](images/before-settings-shortcuts-dark.png) | ![Shortcuts](images/settings-shortcuts-dark.png) |

Additional views include [clipboard only](images/destination-copyOnly.png), [increased contrast](images/popover-recording-dark-contrast.png) and the full preview at [578 points](images/preview-width-578.png) and [920 points](images/preview-width-920.png).

## Findings and coverage

| Area | Finding or risk | Resolution and evidence |
| --- | --- | --- |
| Capture and recording | Medium. Open either mode and scan repeated instructions. | Retain hints in tooltips and accessibility descriptions. 358-point width retained. First-run height fell from 430 to 390 points and 510 to 471 for recording. Switched modes in the installed app. |
| Settings and permissions | Medium. Clipboard only can sound memory-only. | Panel and Settings disclose temporary disk storage. macOS decides when to purge unsaved copies. Confirmed both audio sources off and no new permission grant. |
| Floating and full previews | High. Return could confirm Trash while the pointer was elsewhere. | Removed the destructive default. Cancel occupies the old Trash position. Timeout tracks focus and confirmation. Inspect synthetic images at two widths. No real media was trashed. |
| History and recovery | Medium. Opening the panel and activating the app can repeat directory reads. | One listing, 45 ms coalescing window and cancellation checks. A 100-refresh test verifies the final folder. Staged files remain intact. |
| Selection, countdown and shortcuts | Low. Secondary actions and overlay edges were faint. | Visible Cancel surface, stronger hint and increased contrast outline, opaque countdown option. Geometry and shortcut tests passed. Physical mixed-scale displays remain open. |
| Media, lifecycle and files | Incorrect crop, cancellation, collisions, empty movies, permissions and old settings | XCTest, generated-window probe, full decode and timestamp checks. See [verification](VERIFICATION.md). |
| Package and update | Replacing an active build or changing identity | Verified idle state, backed up app and preferences locally, compared signing authorities and entitlements, checked the extracted app and installed that executable. No data migration or new dependencies. |

Reviewed Apple’s [accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility), [buttons](https://developer.apple.com/design/human-interface-guidelines/buttons) and [Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass) guidance alongside [Xcode release notes](https://developer.apple.com/documentation/xcode-release-notes) and [security releases](https://support.apple.com/en-us/100100). Retained Swift 6 strict concurrency and macOS 15 support. System controls adapt to the installed OS. No third-party runtime packages were added.
