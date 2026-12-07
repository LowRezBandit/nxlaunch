# Agent Guidelines

This file defines repository-specific standards and verification rules for AI coding assistants working in **nxLaunch**. For human contributor guidelines, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Shared Skills

General Swift, Concurrency, Testing, Profiling, and macOS packaging standards are provided by installed global skills—follow them alongside the repo-specific rules below:

- **Language & Tooling:** `write-swift`, `swift-concurrency`, `swift-testing-expert`, `axiom-macos`, `instruments-profiling`, `macos-spm-app-packaging`
- **Architecture Reference:** `macos-app-architecture` (apply its Swift idioms, subprocess, error-handling, and SwiftPM packaging rules; **override:** `nxLaunch` is pure **AppKit + CoreAnimation** with no SwiftUI, so its SwiftUI MV/View/Observation rules do not apply)

## Product & Design Context

- **Product & Design Docs:** See [docs/PRODUCT.md](docs/PRODUCT.md) and [docs/DESIGN.md](docs/DESIGN.md) (with sidecar `.impeccable/design.json`).

## Build & Verify

- **Platform:** macOS 14.0+ (Apple Silicon `arm64`, `swiftc -swift-version 5` via `Makefile`).
- **Commands:**
  - `make` — Build `dist/nxLaunch.app` (icons, `Assets.car`, Swift binary, ad-hoc codesign).
  - `make run` — Build and launch `dist/nxLaunch.app`.
  - `make install` — Install to `/Applications/nxLaunch.app`.
  - `make test` — Run `swift test` (`ConfigTests`, `GameScannerTests`, `StateTests`).
  - `make clean` — Remove `build/`.
  - `swiftformat --lint .` & `swiftlint lint` — Run after Swift edits (`swiftformat .` to auto-format).

## Repo-Specific Guardrails

### 1. Concurrency & Safety

- Use Swift Concurrency (`Task`, `async`/`await`, `@MainActor`) rather than `DispatchQueue.main.async` or completion handlers; never use `@unchecked Sendable` without a verified lock, and isolate only UI-bound properties to `@MainActor`.
- Never force-unwrap (`!`), use `try!`, or write empty `catch {}` blocks; log or surface an actionable status message.

### 2. AppKit, CoreAnimation & Performance Discipline

- **Never** perform synchronous image decoding, pixel scanning, or directory traversal on `@MainActor` when loading or scrolling the game library.
- **Never** leak `CADisplayLink`, `Task`, `DispatchSourceTimer`, or `NWPathMonitor` instances—always cancel/invalidate them in `deinit` or `releaseIcon()`.
- **Always** pause background timers/polling and release icon caches while a launched game is running to keep idle overhead near zero.
- **Always** match `CATransaction.setDisableActions(true)` when updating mask/layer frames inside `layout()` so resizing never animates unintended frame jumps.

### 3. Input Parity & UI Consistency

- **Never** add a UI control that only works with one input method—every interactive view must work seamlessly with **controller**, **keyboard**, and **mouse/trackpad** (`NSTrackingArea` hover + `mouseDown`).
- **Never** leave views without explicit **loading**, **empty**, and **error** states, or let loading indicators cause layout shifts in adjacent controls.
- **Always** use `Theme` color tokens and keep controller button glyphs (`ControllerGlyphs`) in sync with keyboard hints.

### 4. Testing

- Write all unit tests with Apple's `Testing` framework (`@Suite`, `@Test`, `#expect`, `#require`) in focused files under `Tests/` (never `XCTest` unless testing UI with `XCUIApplication`).
