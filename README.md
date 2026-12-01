<div align="center">

<img src="assets/nxLaunch.svg" alt="nxLaunch Icon" width="128" height="128" />

# nxLaunch

**Your Mac, transformed into a console.**

A fullscreen TV-mode launcher for **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)** games.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-orange.svg)](https://swift.org)
[![GitHub Issues](https://img.shields.io/github/issues/LowRezBandit/nxlaunch)](https://github.com/LowRezBandit/nxlaunch/issues)

<br />
<br />

<img src="assets/screenshots/shelf-hero.png" alt="nxLaunch Shelf Mode" width="100%" />

</div>

---

## Pick Up. Press Play.

- **Built for the Couch. Ready for Everything.**
  Lean back with your favorite contoller, and controller—button glyphs adapt automatically. Prefer a desk? Full mouse, trackpad, and keyboard support are built right in.
- **Your Library, Your Way.**
  Switch on the fly between five clean layouts. Let the backdrop shift dynamically with every game, or lock in your favorite color.
- **Pure Console Feel.**
  Every move is tactile with audio and subtle controller haptics. Launch a game straight into fullscreen and bring you right back when you quit, all seamlessly.
- **Fast & Lightweight.**
  Written in pure native Swift. Launches in an instant, ultra light on RAM so every bit of performance goes to your games.
- **Standalone or with nxCompile.**
  Point it at any folder including removable drives with automatic plug-and-play detection, or let it auto-detect your **[nxCompile](https://github.com/LowRezBandit/nxcompile)** library out of the box.

---

## See It in Action

<p align="center">
  <img src="assets/screenshots/layout-modes.gif" alt="Five Layout Modes" width="100%" /><br />
  <sub><strong>Five Layout Modes</strong> — Cycle seamlessly between Grid S, Grid M, Grid L, Shelf M, and Shelf L</sub>
</p>

<table>
  <tr>
    <td width="50%" align="center">
      <img src="assets/screenshots/dynamic-selection.gif" alt="Dynamic Selection Backdrop" /><br />
      <sub><strong>Dynamic Backdrop</strong> — Ambient glow and border ring adapt to every game</sub>
    </td>
    <td width="50%" align="center">
      <img src="assets/screenshots/static-themes.gif" alt="Custom Static Themes" /><br />
      <sub><strong>Custom Themes</strong> — Lock in your favorite static backdrop with a crisp white-silver ring</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="assets/screenshots/settings.png" alt="Controller-First Settings" /><br />
      <sub><strong>Settings</strong> — Full controller &amp; mouse support with nxCompile auto-detection</sub>
    </td>
    <td width="50%" align="center">
      <img src="assets/screenshots/launch-spotlight.png" alt="Spotlight Launch" /><br />
      <sub><strong>Spotlight Launch</strong> — Console-like transition straight into fullscreen gameplay</sub>
    </td>
  </tr>
</table>

---

## Controls

| Action                            | Controller                 | Mouse / Keyboard                               |
| --------------------------------- | -------------------------- | ---------------------------------------------- |
| Navigate                          | **D-Pad** / **Left Stick** | **Arrow Keys** / **Click** / **Scroll**        |
| Launch Game                       | **A**                      | **Double-Click** / **Return**                  |
| Game Options                      | —                          | **Right-Click**                                |
| Page Jump                         | **L1 / R1** or **L2 / R2** | **Click Dots** / **PgUp / PgDn** / **`[` `]`** |
| Jump to First / Last              | —                          | **Home / End**                                 |
| Sort (`Recent` · `A–Z` · `Z–A`)   | **Y**                      | **Click Sort** / **Tab**                       |
| View (`Grid S/M/L` · `Shelf M/L`) | **Options** / **R3**       | **Click View** / **G**                         |
| Rescan Library                    | **X**                      | **Click Rescan** / **R**                       |
| Settings                          | **Menu (+)**               | **Click Settings** / **`,`**                   |
| Quit / Back                       | **B**                      | **Click Quit** / **Esc**                       |

---

## Quick Start

Requires **macOS 14.0+** (Apple Silicon) and **Xcode**.

```bash
git clone https://github.com/LowRezBandit/nxlaunch.git
cd nxlaunch
make
make install
```

Launch **nxLaunch** from `/Applications`, press **Menu (+)** or **`,`** to open **Settings**, and choose your games folder.

---

## Disclaimer

nxLaunch is a companion frontend for **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)**. It does **not** include any copyrighted game files, firmware, or encryption keys.
