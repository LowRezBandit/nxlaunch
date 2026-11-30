<div align="center">

<img src="assets/nxLaunch.svg" alt="nxLaunch Icon" width="128" height="128" />

## nxLaunch

A lightweight fullscreen TV-mode launcher for **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)** macOS game bundles.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-orange.svg)](https://swift.org)
[![GitHub Issues](https://img.shields.io/github/issues/LowRezBandit/nxlaunch)](https://github.com/LowRezBandit/nxlaunch/issues)

</div>

---

## Features

### Library Scanning & nxCompile Integration
- **Scoped Directory Scanning:** Scans only the directories configured in Settings (`~/.config/nxlaunch/config.json`), resolving `.app` bundles, symlinks, and Finder aliases up to 2 levels deep.
- **nxCompile Integration:** Automatically detects **[nxCompile](https://github.com/LowRezBandit/nxcompile)** (or legacy NXNative Builder) and offers its output folder directly in Settings.
- **Flexible Filtering:** Toggle **Only nxnative Games** (`DMTitleID` detection) to keep the grid focused on Switch ports or include any macOS `.app` bundle in the folder.

### Layouts, Visuals & Navigation
- **Four Layout Modes:** Switch seamlessly between **`5×4`**, **`4×3`**, **`3×2`**, and the Switch-style 1-row horizontal **`Shelf`** carousel.
- **Dynamic Ambient & Card Glows:** Extracts vibrant accent colors from each game's icon for the pulsing selection border, spotlight launch glow, and smooth top-edge ambient gradient.
- **Spotlight Launch Transition:** Press-in confirmation followed by a smooth spotlight cross-dissolve into the game.
- **Zero-Bloat Performance:** Pure AppKit + CoreAnimation (`< 15 MB` RAM, `0%` CPU when idle). Releases icon caches and pauses timers and controller polling while a game is running.
- **Zen UI Audio & CoreHaptics:** Built-in **[uisfx](https://github.com/romainsimon/uisfx)** Zen sound effects and subtle controller haptics (both independently toggleable in Settings).

### Seamless Game Lifecycle
- **Fullscreen Direct Launch:** Launches `nxnative` bundles with `--no-launcher` and `DM_FULLSCREEN=1`.
- **Automatic Return & TV Mode:** Watches the launched game process (including two-stage/relaunching apps), re-activates nxLaunch when you quit (`⌘Q` or controller Home), and optionally prevents display sleep (`IOPMAssertion`).
- **Multi-Appearance App Icon:** Includes Light, Dark Mode, and Tinted macOS icon assets compiled into `Assets.car`.

---

## Controls

| Action | Controller | Keyboard / Mouse |
|---|---|---|
| Navigate | **D-Pad** / **Left Stick** | **Arrow Keys** / **Click** |
| Launch Game | **A** | **Return** / **Double-Click** |
| Page Up / Down (Left / Right in Shelf) | **L1 / R1** (or **L2 / R2**) | **PgUp / PgDn** or **`[` / `]`** |
| Jump to First / Last | — | **Home / End** |
| Cycle Sort (`Recent` · `A–Z` · `Z–A`) | **Y** | **Tab** |
| Cycle Layout (`5×4` · `4×3` · `3×2` · `Shelf`) | **Options** / **R3** | **G** |
| Rescan Library | **X** | **R** |
| Open Settings | **Menu (+)** | **`,`** |
| Quit Prompt / Back | **B** | **Esc** |

---

## Prerequisites
- **macOS 14.0+** (Sonoma or newer, Apple Silicon `arm64`)
- **Xcode** (`swiftc`, `actool`, `sips`, `iconutil`, and `codesign` are used by the `Makefile`)

---

## Quick Start (Build from Source)

```bash
# 1. Clone the repository
git clone https://github.com/LowRezBandit/nxlaunch.git
cd nxlaunch

# 2. Build the macOS .app bundle (outputs to build/nxLaunch.app)
make

# 3. Run or install to /Applications
make run
make install
```

On first launch, press **`Menu`** or **`,`** to open **Settings** and configure your **Games Folder**, **Only nxnative Games**, **UI Sounds**, **Controller Haptics**, and **Keep Screen Awake** preferences.

---

## Configuration

Settings and launcher state are persisted under `~/.config/nxlaunch/`:

- **`~/.config/nxlaunch/config.json`**
  ```json
  {
    "games_dir": [
      "~/Applications/nxnative"
    ],
    "only_nxnative": true,
    "sounds_enabled": true,
    "haptics_enabled": true,
    "keep_screen_awake": true
  }
  ```
- **`~/.config/nxlaunch/state.json`** — Stores last selected game, last played timestamps, sort mode (`recent` / `az` / `za`), and layout (`5x4` / `4x3` / `3x2` / `shelf`).

---

## Project Structure

```text
nxlaunch/
├── Makefile                # Builds Assets.car, nxLaunch.icns, and build/nxLaunch.app
├── Info.plist              # Bundle metadata, AppIcon, and ExtendedGamepad declaration
├── src/
│   ├── main.swift          # @main entry point
│   ├── AppDelegate.swift   # Window lifecycle, input bindings, sleep assertion, rescanning
│   ├── Config.swift        # Persistent config & nxCompile folder auto-detection
│   ├── State.swift         # Persistent selection, sort mode, and grid layout state
│   ├── GameScanner.swift   # Scoped .app bundle scanner (symlinks & Finder aliases)
│   ├── GameLauncher.swift  # Async NSWorkspace launcher & process exit watcher
│   ├── ControllerInput.swift # GameController polling, dynamic glyphs & accelerating repeat
│   ├── LauncherView.swift  # Grid/Shelf layout, ambient glow, marquee & spotlight overlay
│   ├── SettingsView.swift  # Controller-navigable preferences overlay
│   ├── SoundFX.swift       # Cached Zen audio playback with rapid-scroll throttling
│   └── Haptics.swift       # CoreHaptics controller feedback
├── assets/
│   ├── nxLaunch.svg        # Default Light macOS icon source
│   ├── nxLaunch-dark.svg   # Dark Mode macOS icon source
│   ├── nxLaunch-tinted.svg # Tinted macOS icon source
│   ├── Assets.xcassets/    # Multi-appearance AppIcon catalog
│   └── sounds/zen/         # uisfx Zen MP3 sound pack
└── docs/                   # Planning and design notes
```

---

## Disclaimer

nxLaunch is a companion frontend for **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)**. It does **not** include any copyrighted game files, firmware, or encryption keys.
