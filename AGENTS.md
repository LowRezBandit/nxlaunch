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

### 2. AppKit, CoreAnimation & GPU Performance Discipline

- **Offload Scrolling & Animations to the GPU:** Use `CABasicAnimation` for shelf/scroll transitions and `CAAnimationGroup` for screensaver animations (Pixel Dust, Starfield, Fireworks, Constellation, Icon Bounce) so interpolation runs on the render server rather than CPU frame loops (`NSTimer`, `DispatchSourceTimer`, or per-frame `layout()`/`CADisplayLink` math).
- **Never** perform synchronous image decoding, pixel scanning, or directory traversal on `@MainActor` when loading or scrolling the game library.
- **Cache Unchanged Chrome:** Do not rebuild static or repeated UI elements (such as footer hints) on every selection change—diff against the cached state and only update when the content actually changes.
- **Never** leak `CADisplayLink`, `Task`, `DispatchSourceTimer`, or `NWPathMonitor` instances—always cancel/invalidate them in `deinit` or `releaseIcon()`.
- **Always** pause background timers/polling and release icon caches while a launched game is running to keep idle overhead near zero.
- **Always** match `CATransaction.setDisableActions(true)` when updating mask/layer frames inside `layout()` so resizing never animates unintended frame jumps.

### 3. Native 4K UI Scaling (`UIScale`)

- **No Hardcoded Display Metrics:** Route all dimensions, spacing, font sizes, stroke widths, shadow radii, margins, and padding through the shared `UIScale` system (`1.0×` at 1080p, `1.33×` at 1440p, `2.0×` at native 4K `3840×2160`).
- **Scale 3D Perspectives, Density & Physics:** Apply `UIScale` to `CATransform3D` perspectives (`m34` and `z`-offsets, e.g., `ProfileStartupView`, `SpotlightTransitionAnimator`), screensaver tile density (Mosaic Wall), and particle burst sizes/physics (Fireworks).
- **Media Framing & Lightbox Scaling:** Allow 16:9 media (such as screenshots in the lightbox) to scale up to fill the frame within `UIScale`-adjusted margins without resizing the window.
- **Cross-View Visual Parity:** Match selection ring stroke widths between Home game icons and All Games tiles, and ensure scroll padding/masks cleanly clip scrolled-off drop shadows.

### 4. Shared Components, Modals & TV Scrolling

- **No Hand-Rolled Overlays:** Build all modals using the shared Modal shell and overlay components in `Sources/Views/Shared/`. Do not create one-off modal chrome, backdrops, or custom shells.
- **Smooth In-Place Modal Transitions:** Animate inner modal state/content changes in place rather than tearing down and recreating the modal view hierarchy.
- **TV-Style Scrollbars:** Hide macOS overlay scrollbars on all scrollable modals (Folder Picker, Save Data, Settings, Description, Game Options) and primary browsing views (Home, All Games).

### 5. Input Parity, Cursor & Hover Consistency

- **Three-Way Input Parity:** Never add a UI control that only works with one input method—every interactive view must work seamlessly with **controller**, **keyboard**, and **mouse/trackpad** (`NSTrackingArea` hover + `mouseDown`).
- **Pointing-Hand Cursors & Hover Feedback:** Apply pointing-hand cursors and visual hover feedback consistently across game cards, All Games cards and labels, modal rows, toggles, background swatches, stepper chevrons, shortcut chips, Skip controls, hero action buttons, and screenshot tiles.
- **Cursor Suppression & Wake Refresh:** Gate pointer visibility through `CursorActivity` so controller/keyboard-primary sessions keep the cursor suppressed, and refresh the active cursor when waking back into pointer input.
- **View Hierarchy & Hit-Testing:** Keep interactive overlay views (such as `HeroDetailsView`) _above_ underlying scroll views in the z-order so buttons and tiles reliably receive mouse hover and click events.
- **States & Tokens:** Never leave views without explicit **loading**, **empty**, and **error** states, or let loading indicators cause layout shifts. Always use `Theme` color tokens and keep controller button glyphs (`ControllerGlyphs`) in sync with keyboard hints.

### 6. Save Data & Backup Conventions

- **Preserve `nxnative` Naming:** Keep the exact `nxnative` save directory and naming structure in all backup/restore flows (local directories, network volumes, and future Cloud Save integration) so manual restores through Finder stay straightforward.
- **Rolling Retention:** Maintain 5 rolling backups per save per player across both per-game (`Game Options`) and global (`Settings > Library > Saves`) flows.

### 7. Testing

- Write all unit tests with Apple's `Testing` framework (`@Suite`, `@Test`, `#expect`, `#require`) in focused files under `Tests/` (never `XCTest` unless testing UI with `XCUIApplication`).

### 8. Modularity & File Organization

- **File Size Discipline:** Aim to keep Swift files under **400 lines** (hard ceiling **600 lines**); extract cohesive types before appending new subsystems to an existing file.
- **Composition Over `internal` Leaks:** Extract self-contained child views, renderers, or coordinators with explicit inputs/callbacks rather than `Class+Part.swift` extensions that force `private` state to become `internal`.
- **Folder Tree:** Keep app lifecycle & top-level coordinators in `Sources/App/`, data models in `Sources/Models/`, services in `Sources/Services/`, shared UI primitives in `Sources/Views/Shared/`, and feature views/subcomponents in `Sources/Views/<Feature>/` (e.g., `Launcher/`, `Screensaver/`, `Settings/`, `GameOptions/`, `Onboarding/`).

### 9. Zero Quick Fixes & Root-Cause Engineering

- **Root-Cause Fixes Only:** Diagnose and fix the underlying cause of bugs, layout glitches, and race conditions; never apply band-aid patches, symptom suppression, or duplicate special-case `if` branches instead of fixing the shared abstraction.
- **No Timing Hacks:** Never use `DispatchQueue.*.asyncAfter`, `Task.sleep`, or `sleep`/`usleep` as arbitrary delays to mask race conditions or AppKit layout timing; use proper state transitions, structured concurrency coordination, or `layout()` / `viewDidLayout()`.
- **No Suppressed Diagnostics or Errors:** Never use `swiftlint:disable`, empty `catch {}` blocks, `nonisolated(unsafe)`, or `@unchecked Sendable` to silence warnings or compiler checks.
- **No Deferred Workaround Markers:** Never leave `TODO`, `FIXME`, `HACK`, or `WORKAROUND` comments in `Sources/` or `Tests/`—complete the clean implementation or track follow-up work in GitHub Issues.
- **No Weakened Tests:** Never skip, delete, or relax assertions in tests to make CI pass.
