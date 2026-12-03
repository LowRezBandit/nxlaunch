# Changelog

All notable changes to **nxLaunch** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
