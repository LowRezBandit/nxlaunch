# Changelog

All notable changes to **nxLaunch** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- **Repository Alignment:** Standardized project layout onto `Sources/{App,Models,Services,Views}/`, `Tests/`, `Resources/`, and `docs/`, outputting to `dist/nxLaunch.app` via `Makefile`.
- **GitHub Automation:** Added CI workflow (`.github/workflows/ci.yml`) and tag-triggered release workflow (`.github/workflows/release.yml`).
- **Code Hygiene:** Added shared `.swiftformat` and `.swiftlint.yml` configurations.
