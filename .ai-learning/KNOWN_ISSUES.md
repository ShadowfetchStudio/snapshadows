# Known issues and open risks

- No Developer ID certificate on the build Mac: builds are ad-hoc signed and cannot be notarized. Public binary distribution is blocked on the owner enrolling and installing a Developer ID Application certificate.
- No license selected (README says so). Must be decided by the owner before public release.
- Long-duration recording (2 h at 1080p), audio sync with system audio + mic, window-picker flow, mixed-scale/portrait displays, VoiceOver pass and Intel hardware are all unverified (see docs/VERIFICATION.md "Open manual checks").
- Finalization watchdog is a fixed 30 s. Whether very long recordings finalize within that is unmeasured.
- Microphone disconnect is only treated as fatal when no default input remains; whether ScreenCaptureKit follows a changed default device is unverified.
- `default.profraw` can appear in the repo root after coverage runs (ignored by git).
