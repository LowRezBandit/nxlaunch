# Changelog

All notable changes to **nxLaunch** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.4.0] - 2026-12-08

### Added

- **Idle Screensavers:** Added an automatic idle screensaver system with configurable timeouts (`Off`, `2 min`, `5 min`, `10 min`), manual `S` shortcut, Settings preview (press `A` / `Return` on **Screensaver Style**), and direct launch of the spotlighted game (`A` / `Return` / click).
- **Eight Screensaver Styles + Random:** Added **Constellation**, **Icon Bounce**, **Attract Mode** (eShop screenshots with Ken Burns motion), **Pixel Dust**, **Starfield**, **Mosaic Wall**, **Color Aura**, **Waves**, and **Random**, all sharing a 4K-ready **Clock / Title / Publisher · Year / Play** HUD and pausing automatically while a game is running.

### Changed

- **Hero Play Row:** Moved the *Last Played* and *Time Played* chips inline with the Play button row and refined Play button width.

### Fixed

- **Notch-Safe Toast Positioning:** Updated top-center toast notifications (controller connection, library scan, and error toasts) to respect the top safe area so they are no longer obscured by the MacBook notch in fullscreen mode.
- **Hero Backdrop Render Order:** Fixed backdrop render order when opening the app.
- **Screensaver Launch Cancel:** Restored the selected card's zoomed/lifted state when cancelling a game launch triggered from a screensaver.

## [1.3.0] - 2026-12-07

### Added

- **Multi-Controller Status UI:** Displays all connected controllers in the header bar with player numbers, battery percentages, charging state, and low-battery warnings (`<= 20%`).
- **Controller Player LEDs:** Automatically syncs player indices and updates controller player LEDs and lightbars over USB and Bluetooth for Nintendo Switch / Switch 2 (Pro Controller, Joy-Con, and combined Joy-Con pairs), DualSense, and DualShock 4.
- **Cancellable Game Launch Overlay:** Added a 1.5-second cancellable launch window (`Esc`, `B`, or click) with in-flight launch cancellation support.

### Changed

- **Launch Animations & Hero Artwork:** Refined launch overlay animations and added instant cached hero artwork display when switching games.

### Fixed

- **UI Clock Sync:** Fixed the header clock pausing and failing to resync after quitting a game.
- **Launch Cancel Hint Alignment:** Fixed the launch overlay cancel hint aligning left instead of center on subsequent launches after aborting or quitting a game.
- **Game Options Scrolling:** Fixed the Game Options modal not scrolling the expanded Advanced section into view and refined modal layout behavior.

## [1.2.0] - 2026-12-03

### Added

- **Hero Layout & Backdrop:** Added a new Hero layout with full-screen game artwork backdrops, along with a setting to turn the backdrop on or off.
- **Game Details & Screenshot Gallery:** Added automatic online lookup for game descriptions, genres, release dates, publishers, and screenshots, with a full game details view and screenshot gallery.
- **Play Time & Last Played:** Added automatic tracking for total play time and when each game was last played.

### Changed

- **Sound Effects & App Icon:** Switched UI sound effects to a cleaner minimal sound set and refreshed the app icon.

## [1.1.0] - 2026-12-03

### Added

- **Per-Game Options:** Added controller-, keyboard-, and mouse-navigable `GameOptionsView` modal overlay and `GameSettings` model for per-game launch configuration (`launcher.json` and `env.txt` overrides), plus unit tests in `Tests/GameSettingsTests.swift`.
- **GitHub Automation:** Added CI workflow (`.github/workflows/ci.yml`) and tag-triggered release workflow (`.github/workflows/release.yml`).
- **Code Hygiene:** Added shared `.swiftformat` and `.swiftlint.yml` configurations.

### Changed

- **Repository Alignment:** Standardized project layout onto `Sources/{App,Models,Services,Views}/`, `Tests/`, `Resources/`, and `docs/`, outputting to `dist/nxLaunch.app` via `Makefile`.
- **Settings & Documentation:** Refined the Settings menu layout and updated `README.md` and settings screenshots.
