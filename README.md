<div align="center">

<img src="Resources/nxLaunch.svg" alt="nxLaunch Icon" width="128" height="128" />

# nxLaunch

A sleek, controller-first TV launcher for your **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)** games.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/LowRezBandit/nxlaunch/actions/workflows/ci.yml/badge.svg)](https://github.com/LowRezBandit/nxlaunch/actions/workflows/ci.yml)

<br />

<img src="docs/screenshots/hero.jpg" alt="nxLaunch Hero Mode" width="100%" />

</div>

---

## Pick Up and Press Play.

Hooked up your Mac to the living room TV? Or just tired of hunting through Finder to launch your nxnative Switch games? **nxLaunch** turns your nxnative game folder into a beautiful console dashboard.

Jump straight into fullscreen, browse your library with a controller, tweak a games' launch options, and drop right back into the nxLaunch the moment you finish a game.

---

### Built for the Couch (and the Desk)

Grab any console controller—it connects automatically with input sound effects and haptics. Playing at a desk? Full mouse, trackpad, and keyboard navigation work seamlessly alongside it.

<p align="center">
  <img src="docs/screenshots/hero-2.jpg" alt="Controller Navigation in Hero Mode" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/launch-spotlight.jpg" alt="Game Details and Launch Spotlight" width="100%" />
</p>

### Switch Layouts on the Fly

Flip between compact views for large libraries or widescreen display for living-room browsing, all with a single button press.

<p align="center">
  <img src="docs/screenshots/layout-modes.gif" alt="Switching Between Grid, Shelf, and Hero Layouts" width="100%" />
</p>

### Dynamic Backdrops & Custom Themes

Let the interface check each game's artwork to shift the atmosphere as you browse—or lock in one of **9 built-in presets** to match your setup.

<p align="center">
  <img src="docs/screenshots/grid-dynamic.gif" alt="Dynamic Selection Backdrop" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/static-themes.gif" alt="Custom Static Color Themes" width="100%" />
</p>

### Game Launch Options & Controller-First Settings

Configure any games' launch options before you start playing. Manage your games and launcher experience straight from your controller without ever reaching for a mouse. From **Video & Sound**, you can also switch TV resolution, refresh rate, HDR, and audio output with automatic keep-or-revert safety and desktop restore on quit. With **In-Game Switcher**, you can quick-return to **nxLaunch** mid-game to pause, resume, or quit without losing your place.

<p align="center">
  <img src="docs/screenshots/game-settings.jpg" alt="Per-Game Options" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/settings.jpg" alt="Controller-First Settings" width="100%" />
</p>

### Screensaver Ambience

Take a break between games and relax with 9 specially crafted screensavers.

<p align="center">
  <img src="docs/screenshots/screensaver-3.jpg" alt="Controller-First Settings" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/screensaver-2.jpg" alt="Controller-First Settings" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/screensaver-1.jpg" alt="Controller-First Settings" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/screensaver-4.jpg" alt="Controller-First Settings" width="100%" />
</p>

### Pure Speed, Zero Overhead

Written for macOS with no background bloat. nxLaunch opens instantly and uses **0% CPU** while you play so every ounce of Apple Silicon performance goes to you.

### Plug-and-Play External Libraries

Store your games on an external SSD? Point nxLaunch at any folder, let it auto-detect your **[nxCompile](https://github.com/LowRezBandit/nxcompile)** directory out of the box.

---

## Works Great with nxCompile

Need an easy way to turn your Switch dumps into native macOS games? **[nxCompile](https://github.com/LowRezBandit/nxcompile)** handles your library, updates, DLC, and custom build scripts in a native GUI.

<br />

<div align="center">

<a href="https://github.com/LowRezBandit/nxcompile">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxcompile/main/Resources/nxCompile.svg" alt="nxCompile Icon" width="96" height="96" />
</a>

#### Build Your Library with [nxCompile](https://github.com/LowRezBandit/nxcompile)

<a href="https://github.com/LowRezBandit/nxcompile">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxcompile/main/docs/screenshots/main-screen.png" alt="nxCompile Main Window" width="75%" />
</a>

<br />

[![View nxCompile](https://img.shields.io/badge/View_nxCompile-1663B8?style=for-the-badge&logo=github&logoColor=white)](https://github.com/LowRezBandit/nxcompile)

</div>

<br />

---

## Controls

<table width="100%">
  <thead>
    <tr>
      <th align="left" width="32%">Action</th>
      <th align="left" width="30%">Controller</th>
      <th align="left" width="38%">Mouse / Keyboard</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><strong>Navigate</strong></td>
      <td><kbd>✚ D-Pad</kbd> / <kbd>🕹️ L-Stick</kbd></td>
      <td><kbd>↑</kbd> <kbd>↓</kbd> <kbd>←</kbd> <kbd>→</kbd> / Click / Scroll</td>
    </tr>
    <tr>
      <td><strong>Launch Game</strong></td>
      <td><kbd>Ⓐ</kbd></td>
      <td>Double-Click / <kbd>⏎ Return</kbd></td>
    </tr>
    <tr>
      <td><strong>Game Options</strong></td>
      <td><kbd>Ⓧ</kbd></td>
      <td>Right-Click</td>
    </tr>
    <tr>
      <td><strong>Page Jump</strong></td>
      <td><kbd>L1</kbd> <kbd>R1</kbd> / <kbd>L2</kbd> <kbd>R2</kbd></td>
      <td>Click Dots / <kbd>PgUp</kbd> <kbd>PgDn</kbd> / <kbd>[</kbd> <kbd>]</kbd></td>
    </tr>
    <tr>
      <td><strong>Jump to First / Last</strong></td>
      <td>—</td>
      <td><kbd>Home</kbd> / <kbd>End</kbd></td>
    </tr>
    <tr>
      <td><strong>Sort</strong> (<code>Recent</code> · <code>A–Z</code> · <code>Z–A</code>)</td>
      <td><kbd>Ⓨ</kbd></td>
      <td>Click Sort / <kbd>⇥ Tab</kbd></td>
    </tr>
    <tr>
      <td><strong>View</strong> (<code>Grid S/M</code> · <code>Shelf M/Hero</code>)</td>
      <td><kbd>⧉ Options</kbd> / <kbd>Ⓡ3</kbd></td>
      <td>Click View / <kbd>G</kbd></td>
    </tr>
    <tr>
      <td><strong>Rescan Library</strong></td>
      <td><kbd>Ⓛ3</kbd></td>
      <td>Click Rescan / <kbd>R</kbd></td>
    </tr>
    <tr>
      <td><strong>Settings</strong></td>
      <td><kbd>☰ Menu</kbd></td>
      <td>Click Settings / <kbd>,</kbd></td>
    </tr>
    <tr>
      <td><strong>Quick-Return to nxLaunch</strong></td>
      <td><kbd>Start</kbd> + <kbd>Select</kbd> / <kbd>Home</kbd></td>
      <td><kbd>⌘⇧⎋</kbd></td>
    </tr>
    <tr>
      <td><strong>Quit / Back</strong></td>
      <td><kbd>Ⓑ</kbd></td>
      <td>Click Quit / <kbd>⎋ Esc</kbd></td>
    </tr>
  </tbody>
</table>

---

## Installation

### Download Pre-built Binary (Recommended)

No Xcode or external dependencies are required—just macOS 14.0+ on Apple Silicon:

1. Download the latest `.zip` from the **[Releases](https://github.com/LowRezBandit/nxlaunch/releases)** page, unzip it, and move **nxLaunch.app** to `/Applications`.
2. **Allow the unsigned app in macOS Gatekeeper:** Because the app is not notarized with an Apple Developer ID, clear the quarantine attribute before opening:
   ```bash
   xattr -cr "/Applications/nxLaunch.app"
   ```
   _(Alternatively, open **System Settings → Privacy & Security** after attempting to launch and click **Open Anyway**.)_
3. Open **nxLaunch**, press **`☰ Menu`** on your controller or **`,`** on your keyboard to open **Settings**, and select your games folder.

### Build from Source

Requires **macOS 14.0+** (Apple Silicon) and **Xcode**.

```bash
git clone [https://github.com/LowRezBandit/nxlaunch.git](https://github.com/LowRezBandit/nxlaunch.git)
cd nxlaunch
make
make install
```

To build and run the test suite via Swift Package Manager:

```bash
swift build
swift test
```

---

## Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup and PR guidelines, and [AGENTS.md](AGENTS.md) if you use an AI coding assistant.

---

## License

This project is licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.

---

## Disclaimer

nxLaunch is a companion frontend for **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)**. It does **not** include any copyrighted game files, firmware, or encryption keys.

nxLaunch / nxCompile is an independent, open-source project and is not affiliated with, endorsed, or sponsored by Nintendo Co., Ltd. All product names, logos, game titles, screenshots, and artwork shown in this repository are the property of their respective owners and are used solely for illustrative, educational, and compatibility-demonstration purposes.
