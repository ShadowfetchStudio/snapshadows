# Improvement backlog (prioritized, 2026-12-15)

1. Owner: one hands-on pass of the 0.2 flows (floating preview, clipboard-only Save, Trash, Open Recent, permission card on a fresh account, status item colors). Record results in TEST_HISTORY.
2. Owner: Developer ID certificate for notarized distribution; then a versioned release script (zip + SHA-256) next to install.sh.
3. Measure a 30–120 min 1080p recording: memory, CPU, energy, finalization time vs the new size-based watchdog.
4. Audio sync test with a tone + clap marker (system audio, mic, both).
5. Shortcut key recorder (press a combination) with system-shortcut detection, keeping the picker as fallback.
6. VoiceOver and keyboard-only pass of the selection overlay and the floating preview (the panel's labels are now asserted by a test).
7. Optional cleanup of old clipboard-only temp files at launch (only files SnapShadows created, older than a day), if the owner wants it.
8. Test Native @ 60 fps on a Retina display; consider HEVC for sources above 4096 × 2304.
