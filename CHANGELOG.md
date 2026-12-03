# Changelog

All notable changes to **nxLaunch** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2026-12-03

### Added

- **Per-Game Options:** Added controller-, keyboard-, and mouse-navigable `GameOptionsView` modal overlay and `GameSettings` model for per-game launch configuration (`launcher.json` and `env.txt` overrides), plus unit tests in `Tests/GameSettingsTests.swift`.
- **GitHub Automation:** Added CI workflow (`.github/workflows/ci.yml`) and tag-triggered release workflow (`.github/workflows/release.yml`).
- **Code Hygiene:** Added shared `.swiftformat` and `.swiftlint.yml` configurations.

### Changed

- **Repository Alignment:** Standardized project layout onto `Sources/{App,Models,Services,Views}/`, `Tests/`, `Resources/`, and `docs/`, outputting to `dist/nxLaunch.app` via `Makefile`.
- **Settings & Documentation:** Refined the Settings menu layout and updated `README.md` and settings screenshots.
