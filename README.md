<div align="center">

<img src="Resources/nxLaunch.svg" alt="nxLaunch Icon" width="128" height="128" />

# nxLaunch

### Pick up. Press play.

Turn your Mac into something it was never built to be: a gaming console for the big screen. Ready for your **[nxCompile](https://github.com/LowRezBandit/nxcompile)** and **[nxnative](https://github.com/seedds/nxnative)** library.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/LowRezBandit/nxlaunch/actions/workflows/ci.yml/badge.svg)](https://github.com/LowRezBandit/nxlaunch/actions/workflows/ci.yml)

<br />

<img src="docs/screenshots/showcase-hero.jpg" alt="nxLaunch Hero Dashboard" width="100%" />

</div>

---

## Finder was never meant for a couch.

Hook your Mac up to a TV, or sit at your desk, and go straight to your games. **nxLaunch** swaps Finder windows and the Dock for a full-screen game shelf built around your controller. Reactive backdrops, game details, screenshot galleries, and fullscreen launch are already sitting there waiting.

### Browse, launch, play, then switch and try something else.

Your 12 most recently played titles sit front and centre on the **Home** shelf. Want the full list? One button opens **All Games**, where you can swap layouts without hunting through menus.

<p align="center">
  <img src="docs/screenshots/showcase-library.jpg" alt="Home Shelf and All Games Grid" width="100%" />
</p>

Hit **Play**. nxLaunch gets out of the way and drops you straight into fullscreen.

<p align="center">
  <img src="docs/screenshots/showcase-launch.jpg" alt="Cancellable Fullscreen Game Launch" width="100%" />
</p>

---

## Step out without losing your spot.

Need to check something or switch games mid-session? Tap Quick-Return and you are back in nxLaunch.

- **Paused in the background:** Your running game pauses until you come back.
- **One-tap switching:** Pick another title. nxLaunch closes the paused game and launches the next one for you.

<p align="center">
  <img src="docs/screenshots/showcase-quick-return-1.jpg" alt="In-Game Quick-Return and Fast Switching Step 1" width="100%" />  
</p>

<p align="center">  
  <img src="docs/screenshots/showcase-quick-return-2.jpg" alt="In-Game Quick-Return and Fast Switching Step 2" width="100%" />
</p>

<p align="center"> 
  <img src="docs/screenshots/showcase-quick-return-3.jpg" alt="In-Game Quick-Return and Fast Switching Step 3" width="100%" />
</p>

---

## The room follows the game.

As you browse, nxLaunch reads each game's artwork and shifts the backdrop colour to match. Prefer something more consistent? Lock in one of **9 built-in colour themes**.

<p align="center">
  <img src="docs/screenshots/showcase-themes.jpg" alt="Dynamic Backdrops and 9 Built-In Themes" width="100%" />
</p>

---

## One Mac. Up to four players.

Sharing a console works until somebody overwrites your save. Create up to **4 local profiles** with avatars. Each profile gets its own `nxnative` save slot.

- **Age Gating:** Set a per-profile rating limit to hide restricted titles from the library and screensavers, and block them from launching. Supports ESRB, CERO, PEGI, and USK ratings systems.
- **Personal Look:** Every player picks their own background theme, hero artwork, and screensaver.
- **Separate Home Shelves:** Switch profiles and you land on your own games, playtime, and saves.

<p align="center">
  <img src="docs/screenshots/showcase-profiles.jpg" alt="Player Profiles, Age Gating, and Avatar Picker" width="100%" />
</p>

---

## Built for a TV, not a spreadsheet.

You should not need to stand up and grab a mouse to fix your screen resolution.

- **Native 4K Scaling:** Scales cleanly from 1080p to native 4K, so text stays readable from the sofa.
- **Display & Audio:** Change resolution, refresh rate, HDR, and audio output with the controller. Every display change carries a **15-second keep-or-revert** timer, and your desktop settings come back when you quit.
- **Save Backups & Restore:** Back up and restore from the **Save Data** tab or per game, to a local folder or network volume. Keeps 5 rolling backups using `nxnative`'s naming structure, so Finder stays legible if you ever restore manually.

<p align="center">
  <img src="docs/screenshots/showcase-tv-audio.jpg" alt="TV Video and Sound Settings and Per-Game Options" width="100%" />
</p>

---

## Settings per game, saves between players.

Most launchers bury basic switches four dialogs deep. nxLaunch puts them right next to the game.

- **Per-Game Options:** Set docked or handheld mode, language, rumble, LAN play, and advanced options before launch.
- **Copy Saves Between Players:** Share your save from any game with another profile. Or quietly borrow one of theirs.

<p align="center">
  <img src="docs/screenshots/showcase-game-options.jpg" alt="Per-Game Options and Save Management" width="100%" />
</p>

---

## Bring whatever controller is on the table.

Pair an Xbox, PlayStation, or Nintendo Switch controller over Bluetooth or USB. They all just work.

- **Matching Button Icons:** Prompts switch automatically between Xbox, PlayStation, and Switch button icons.
- **Player LEDs & Lightbars:** Works on Switch Pro, Joy-Con pairs, DualSense, and DualShock 4.
- **Haptics & Audio:** Light controller rumble feedback and UI sounds give everything weight and feel.
- **Three-Way Input Parity:** Controller, keyboard, mouse, and trackpad all work on every screen.

---

## Ten screensavers.

Leave the TV alone and it stops looking like a forgotten desktop. Pick from **10 screensavers**: _Fireworks_, _Mosaic Wall_, _Kaleidoscope_, _Constellation_, _Waves_, _Attract Mode_, _Starfield_, _Pixel Dust_, _Color Aura_, and _Icon Bounce_. Each one ships with a clock and a one-press **Play** prompt.

<p align="center">
  <img src="docs/screenshots/showcase-screensavers.jpg" alt="Ten Idle Screensaver Styles" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/showcase-screensavers-1.jpg" alt="Ten Idle Screensaver Styles" width="100%" />
</p>

<p align="center">
  <img src="docs/screenshots/showcase-screensavers-2.jpg" alt="Ten Idle Screensaver Styles" width="100%" />
</p>

---

## Small footprint. External drives welcome.

Written natively in Swift and AppKit, with no Electron shell chewing through your RAM. nxLaunch opens immediately, sits under **15 MB** of memory at idle, and drops to roughly **0% CPU** once a game starts. Your Apple Silicon stays busy running the game.

Keep your library on an external SSD? Point nxLaunch at any folder, or plug in a drive, and your games show up automatically. **[nxCompile](https://github.com/LowRezBandit/nxcompile)** directories are detected out of the box.

---

## Better Together: nxLaunch + nxCompile

Two small apps beat one bloated Swiss army knife. **[nxCompile](https://github.com/LowRezBandit/nxcompile)** turns your base games, updates, and DLC into native macOS apps. **nxLaunch** spots them as soon as they finish building.

<p align="center">
  <img src="docs/screenshots/showcase-nxcompile.jpg" alt="Build with nxCompile and Play in nxLaunch" width="100%" />
</p>

<div align="center">

<a href="https://github.com/LowRezBandit/nxcompile">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxcompile/main/Resources/nxCompile.svg" alt="nxCompile Icon" width="72" height="72" />
</a>

**Ready to build your library?**

[![View nxCompile](https://img.shields.io/badge/Get_nxCompile_on_GitHub-1663B8?style=for-the-badge&logo=github&logoColor=white)](https://github.com/LowRezBandit/nxcompile)

</div>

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
      <td><strong>Select / Play</strong></td>
      <td><kbd>Ⓐ</kbd></td>
      <td>Double-Click / <kbd>⏎ Return</kbd></td>
    </tr>
    <tr>
      <td><strong>Back / Close / Quit</strong></td>
      <td><kbd>Ⓑ</kbd></td>
      <td>Click Back or Quit / <kbd>⎋ Esc</kbd></td>
    </tr>
    <tr>
      <td><strong>Game Options / Quit Active Game</strong></td>
      <td><kbd>Ⓧ</kbd></td>
      <td>Right-Click / <kbd>O</kbd> (<kbd>Q</kbd> to Quit)</td>
    </tr>
    <tr>
      <td><strong>Switch Tab / Page Jump</strong></td>
      <td><kbd>L1</kbd> <kbd>R1</kbd> / <kbd>L2</kbd> <kbd>R2</kbd></td>
      <td>Click Tab or Dots / <kbd>⇥ Tab</kbd> / <kbd>PgUp</kbd> <kbd>PgDn</kbd> / <kbd>[</kbd> <kbd>]</kbd></td>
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
      <td><strong>Sort</strong> (<code>Recent</code> · <code>A–Z</code> · <code>Z–A</code>)</td>
      <td><kbd>Ⓨ</kbd></td>
      <td>Click Sort / <kbd>⇥ Tab</kbd></td>
    </tr>
    <tr>
      <td><strong>All Games / Home</strong></td>
      <td><kbd>⧉ Options</kbd> / <kbd>Ⓡ3</kbd></td>
      <td>Click Home or All Games / <kbd>G</kbd></td>
    </tr>
    <tr>
      <td><strong>Rescan Library</strong></td>
      <td>Settings → Library → Refresh</td>
      <td><kbd>R</kbd></td>
    </tr>
  </tbody>
</table>

---

## Installation

### Download Pre-built Binary (Recommended)

No Xcode needed. You need **macOS 14.0+** on **Apple Silicon**:

1. Download the latest `.zip` from the **[Releases](https://github.com/LowRezBandit/nxlaunch/releases)** page, unzip it, and move **nxLaunch.app** to `/Applications`.
2. **Allow the unsigned app in macOS Gatekeeper:** Because the app is not notarized with an Apple Developer ID, clear the quarantine attribute before opening:
   ```bash
   xattr -cr "/Applications/nxLaunch.app"
   ```
   _(Alternatively, try to launch it once, then open **System Settings → Privacy & Security** and click **Open Anyway**.)_
3. Open **nxLaunch**, press **`☰ Menu`** on your controller or **`,`** on your keyboard to open **Settings**, and select your games folder.

### Build from Source

Requires **macOS 14.0+** (Apple Silicon) and **Xcode**.

```bash
git clone https://github.com/LowRezBandit/nxlaunch.git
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

## How this is built

I designed nxLaunch, argued with Gemini about every detail until it felt right, and directed it to help build and test it. I own the interface decisions, look and feel, sounds, architecture calls, bugs, and every commit that's pushed.

Short version: my own taste and usablility preference is front and foremost, with a high focus on how it `feels`. Gemini does the heavy lifting, and no pretending a small team typed every line by hand.

---

## Contributing

Pull requests and bug reports are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) for setup and PR guidelines, and [AGENTS.md](AGENTS.md) if you run a coding agent.

---

## License

This project is licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.

---

## Disclaimer

nxLaunch is a companion frontend for **[nxnative](https://github.com/seedds/nxnative)** and **[nxCompile](https://github.com/LowRezBandit/nxcompile)**. It does **not** include any copyrighted game files, firmware, or encryption keys.

nxLaunch / nxCompile is an independent, open-source project and is not affiliated with, endorsed, or sponsored by Nintendo Co., Ltd. All product names, logos, game titles, screenshots, and artwork shown in this repository are the property of their respective owners and are used solely for illustrative, educational, and compatibility-demonstration purposes.
