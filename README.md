# nxLaunch

Lightweight fullscreen TV-mode launcher for `nxnative` macOS game bundles.

## Features
- **Zero bloat:** Pure AppKit + CoreAnimation (`< 15 MB` RAM, `0%` CPU when idle). Releases icon caches and pauses timers/controller polling while a game is running.
- **Scoped scanning:** Reads only the directories listed in `~/.config/nxlaunch/config.json` (resolving `.app` bundles, symlinks, and Finder aliases).
- **Controller & Keyboard navigation:**
  - **D-Pad / Left Stick / Arrow keys:** Select game
  - **A / Return:** Launch directly into fullscreen (`--no-launcher` + `DM_FULLSCREEN=1`)
  - **X / R:** Reload config & rescan
  - **L1 / R1 / Tab:** Toggle sort between Recently Played and A–Z
  - **Options / G:** Cycle grid layout (`5×4`, `4×3`, `3×2`)
  - **Menu / ,:** Open Settings
  - **B / Esc:** Open Quit prompt (`A` / `Return` to quit, `B` / `Esc` to cancel)
- **Seamless return:** Watches the launched game process and re-activates the launcher when you quit via the controller's Home button (`HQ_QUIT`) or `⌘Q`.

## Configuration
Created automatically at `~/.config/nxlaunch/config.json` on first run:

```json
{
  "games_dir": [
    "~/Applications/nxnative"
  ],
  "only_nxnative": true
}
```

## Build & Install
```sh
make
make run
# or install to /Applications:
make install
```
