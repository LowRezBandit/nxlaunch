<div align="center">

<img src="Resources/nxLaunch.svg" alt="nxLaunch Icon" width="128" height="128" />

# nxLaunch

A sleek, controller-friendly TV launcher for your **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)** games.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![GitHub Issues](https://img.shields.io/github/issues/LowRezBandit/nxlaunch)](https://github.com/LowRezBandit/nxlaunch/issues)

<br />
<br />

<img src="docs/screenshots/hero.jpg" alt="nxLaunch Hero Mode" width="100%" />

</div>

---

## Pick Up. Press Play.

### Built for the Couch

Lean back with your favorite controller—Xbox, PlayStation, or Switch, they just work.

<p align="center">
  <img src="docs/screenshots/hero-bg-blue.jpg" alt="Hero Mode" width="100%" />
</p>

Prefer a desk? Full mouse, trackpad, and keyboard support are built right in.

### Your Games, Your Way

Switch between layouts seamlessly with the press of a button.

<p align="center">
  <img src="docs/screenshots/layout-modes.gif" alt="Layout Modes" width="100%" />
</p>

### Themes & Backdrops

#### Dynamic Backdrop

Let the UI adapt automatically to each game you highlight.

<p align="center">
  <img src="docs/screenshots/grid-dynamic.gif" alt="Dynamic Selection Backdrop" width="100%" />
</p>

#### Static Color Themes

Have a favorite color? Lock in any of the 9 presets.

<p align="center">
  <img src="docs/screenshots/static-themes.gif" alt="Custom Static Themes" width="100%" />
</p>

### That Native Console Feel

Everything feels snappy and responsive, complete with audio feedback and controller haptics. Launch straight into fullscreen and return to nxLaunch seamlessly when you quit.

<p align="center">
  <img src="docs/screenshots/launch-spotlight.jpg" alt="Spotlight Launch" width="100%" />
</p>

### Controller-First Design

Configure per-game settings before you launch.

<p align="center">
  <img src="docs/screenshots/game-settings.jpg" alt="Game Settings" width="100%" />
</p>

Manage your games folder, filters, audio, haptics, and background themes straight from your controller—no mouse or keyboard required—with full pointer support whenever you need it.

<p align="center">
  <img src="docs/screenshots/settings.jpg" alt="Controller-First Settings" width="100%" />
</p>

### Fast & Lightweight

Written in pure native Swift. Launches in an instant and stays ultra-light on memory so every bit of performance goes to your games.

<!--<br />

<p align="center">
  <img src="docs/perf-banner.svg" alt="nxLaunch Performance — Less than 15 MB Idle Memory, 0% CPU While Gaming, 100% Native Swift & AppKit" width="100%" />
</p>

<br />-->

### Standalone or with nxCompile.

Point it at any folder—including removable drives with automatic plug-and-play, or let it auto-detect your **[nxCompile](https://github.com/LowRezBandit/nxcompile)** library out of the box.

<br />

<div align="center">

<a href="https://github.com/LowRezBandit/nxcompile">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxcompile/main/Resources/nxCompile.svg" alt="nxCompile" width="96" height="96" />
</a>

#### Works best with [nxCompile](https://github.com/LowRezBandit/nxcompile)

<img src="https://raw.githubusercontent.com/LowRezBandit/nxcompile/main/docs/screenshots/main-screen.png" alt="nxCompile Screenshot" width="75%" />

Turn your Switch library into native macOS games.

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
      <td><strong>Quit / Back</strong></td>
      <td><kbd>Ⓑ</kbd></td>
      <td>Click Quit / <kbd>⎋ Esc</kbd></td>
    </tr>
  </tbody>
</table>                 |

---

## Installation (Pre-built Release)

1. Download the latest `.zip` from the **[Releases](https://github.com/LowRezBandit/nxlaunch/releases)** page, unzip it, and move **nxLaunch.app** to `/Applications`.
2. **Allow the unsigned app in macOS Gatekeeper:** Because the app is not notarized with an Apple Developer ID, macOS will block it on first launch:
   ```bash
   xattr -cr "/Applications/nxLaunch.app"
   ```
   _(Or open **System Settings → Privacy & Security** after attempting to launch and click **Open Anyway**.)_

---

## Quick Start (Build from Source)

Requires **macOS 14.0+** (Apple Silicon) and **Xcode**.

```bash
git clone https://github.com/LowRezBandit/nxlaunch.git
cd nxlaunch
make
make install
```

To build and run the test suite with Swift Package Manager:

```bash
swift build
swift test
```

Launch **nxLaunch** from `/Applications`, press **Menu (+)** or **`,`** to open **Settings**, and choose your games folder.

---

## Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup and PR guidelines, and [AGENTS.md](AGENTS.md) if you use an AI coding assistant.

---

## License

This project is licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.

---

## Disclaimer

nxLaunch is a companion frontend for **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)**. It does **not** include any copyrighted game files, firmware, or encryption keys.
