# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

## Users

Mac gamers using Apple Silicon Macs (macOS 14.0+) with **nxCompile** or **nxnative** game libraries, spanning two primary situations:

- **Couch / TV-mode players:** Launching and navigating their game library from a distance using Xbox, PlayStation, or Switch controllers.
- **Desk players:** Browsing, configuring, and launching games with mouse, trackpad, and keyboard.

## Product Purpose

**nxLaunch** is an ultra-lightweight, controller-first, TV-mode macOS game launcher that turns a local folder of `nxnative` and `nxCompile` games into an immediate, console-like living-room or desk experience—letting players pick up a controller or sit at their desk, browse their library, and launch straight into fullscreen gameplay with seamless return on quit.

## Positioning

A pure native Swift & AppKit launcher built for near-zero overhead (<15 MB idle memory, 0% CPU while a game is running) with strict three-way input parity (controller, keyboard, and mouse/trackpad on every screen), tactile Zen audio and controller haptics, and out-of-the-box auto-detection for `nxCompile` libraries and plug-and-play removable drives.

## Operating Context

- **Library & Storage:** Points to any local games folder, auto-detects `nxCompile` libraries, and supports removable drives with automatic plug-and-play detection and manual rescanning.
- **Controller Ecosystem:** Automatically adapts on-screen button glyphs (`ControllerGlyphs`) to connected Xbox, PlayStation, or Switch controllers.
- **In-Game Lifecycle:** Launches games fullscreen and suspends background timers, polling, and icon caches while a game is running, then restores the launcher seamlessly when the game exits.
- **Distribution:** Built via `Makefile` (`swiftc -swift-version 5`, `arm64`, macOS 14.0+) and distributed as an ad-hoc signed `nxLaunch.app` bundle (GPL v3.0).

## Capabilities and Constraints

- **Library Views & Navigation:** Five layout modes (`Grid S/M/L`, `Shelf M/L`), sorting (`Recent`, `A–Z`, `Z–A`), page jumping, and per-game options.
- **Themes & Backdrops:** Dynamic selection backdrop that adapts to the highlighted game, plus 9 preset static color themes (`Theme` tokens).
- **Controller-First Flows:** Onboarding, Folder Picker, and Settings are fully operable via controller without requiring a mouse or keyboard, alongside full keyboard shortcuts and mouse/trackpad hover/click support.
- **Technical Constraints:** Pure native Swift 5, AppKit, CoreAnimation, GameController, CoreHaptics, IOKit, and Network frameworks; macOS 14.0+ Apple Silicon (`arm64`); Swift Concurrency (`async`/`await`, `Task`); no `XCTest` for new unit tests (use Apple's `Testing` framework).
- **Legal & Content Boundaries:** Companion frontend only—must never bundle, ship, or require copyrighted game files, firmware, or encryption keys (`prod.keys`).

## Brand Commitments

- **Name & Tagline:** **nxLaunch** — *"Pick Up. Press Play."*
- **Companion Identity:** Explicitly positioned as a companion to **nxCompile** and **nxnative**.
- **Tactile Feedback:** Console-feel audio feedback (`Resources/sounds/zen/*.mp3`) and controller haptics (`CoreHaptics`).
- **App Icons & Assets:** Custom `nxLaunch` SVG/iconset variants (default, dark, tinted) in `Resources/`.

## Evidence on Hand

- Product documentation and feature overview in [README.md](../README.md) and [CONTRIBUTING.md](../CONTRIBUTING.md).
- Engineering and UI guardrails in [AGENTS.md](../AGENTS.md).
- Brand assets in `Resources/` (`Resources/nxLaunch.svg`) and documentation visuals in `docs/` (`docs/perf-banner.svg`, `docs/screenshots/`).
- Native Swift/AppKit implementation in `Sources/` (`LauncherView.swift`, `SettingsView.swift`, `OnboardingView.swift`, `FolderPickerView.swift`, `ControllerInput.swift`, etc.).
- *Absences:* No user testimonials, external benchmarks beyond the README performance banner, or notarized Apple Developer ID distribution.

## Product Principles

1. **Zero-Friction Console Feel:** Every screen—onboarding, library browsing, folder picking, and settings—must feel immediate, tactile, and operable from the couch.
2. **Strict Input Parity:** No interactive control may favor a single input method; controller, keyboard, and mouse/trackpad are first-class citizens everywhere.
3. **Radical Lightness:** Keep idle memory and CPU overhead near zero, and shed background work and caches completely while a game is running.
4. **Native Craft Over Wrappers:** Build directly on AppKit, CoreAnimation, and Swift Concurrency rather than heavy cross-platform abstractions.
5. **Clean Companion Boundary:** Integrate seamlessly with `nxCompile`, `nxnative`, and removable drives without ever bundling game assets, keys, or firmware.
