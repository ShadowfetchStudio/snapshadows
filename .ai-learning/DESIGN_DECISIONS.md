# Design decisions

- **Never delete user media.** Failed or interrupted captures keep their `.partial` file and the error offers Show in Finder. Cycle 1 added a panel notice that lists leftover staged files from earlier sessions; it only reveals them, never removes them.
- **Menu-bar accessory app** with native NSPopover, SF Symbols, system fonts, Settings window; no Dock icon.
- **Audio inputs default off**; microphone permission is requested only when a recording asks for it.
- **Only the latest capture is remembered, in memory.** No history database.
- **One fixed landscape bounding box per preset** (1920×1080, 1280×720, 854×480), never upscaled, even dimensions, minimum 16 px.
