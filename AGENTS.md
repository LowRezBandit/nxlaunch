# Agent Guidelines

This file defines repository-wide coding standards and verification rules for AI coding assistants working in **nxLaunch**. For human contributor guidelines, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Build & Verify

- **Platform:** macOS 14.0+ (Apple Silicon `arm64`, `swiftc -swift-version 5` via `Makefile`).
- **Commands:**
  - `make` — Build `build/nxLaunch.app` (icons, `Assets.car`, Swift binary, ad-hoc codesign).
  - `make run` — Build and launch `build/nxLaunch.app`.
  - `make install` — Install to `/Applications/nxLaunch.app`.
  - `make clean` — Remove `build/`.

## Anti-Patterns (Forbidden)

Do not generate code matching the "Wrong" examples below. Always use idiomatic Swift Concurrency and native AppKit / CoreAnimation patterns.

### 1. Swift Concurrency & Data Races

- **Never** use `DispatchQueue.main.async` or completion handlers for new asynchronous code.
- **Never** use `@unchecked Sendable` to silence compiler warnings without a verified lock/synchronization mechanism.
- **Never** mark an entire class `@MainActor` if only UI-bound properties need main-thread isolation.

```swift
// ❌ Wrong
DispatchQueue.global().async {
  let games = GameScanner.scan(config: config)
  DispatchQueue.main.async {
    self.updateGames(games)
  }
}

// ✅ Right
Task {
  let games = await Task.detached(priority: .userInitiated) {
    GameScanner.scan(config: config)
  }.value
  await MainActor.run {
    self.updateGames(games)
  }
}
```

### 2. Error Swallowing & Force Unwrapping

- **Never** force-unwrap (`!`) optionals or use `try!` in production targets.
- **Never** write empty `catch {}` blocks that silently discard errors.

```swift
// ❌ Wrong
let url = URL(string: endpoint)!
do {
  try save(data)
} catch {}

// ✅ Right
guard let url = URL(string: endpoint) else {
  return
}
do {
  try save(data)
} catch {
  // Log or surface an actionable status message
}
```

### 3. AppKit, CoreAnimation & Performance Discipline

- **Never** perform synchronous image decoding, pixel scanning, or directory traversal on `@MainActor` when loading or scrolling the game library.
- **Never** leak `CADisplayLink`, `Task`, `DispatchSourceTimer`, or `NWPathMonitor` instances—always cancel/invalidate them in `deinit` or `releaseIcon()`.
- **Always** pause background timers/polling and release icon caches while a launched game is running to keep idle overhead near zero.
- **Always** match `CATransaction.setDisableActions(true)` when updating mask/layer frames inside `layout()` so resizing never animates unintended frame jumps.

### 4. Input Parity & UI Consistency

- **Never** add a UI control that only works with one input method—every interactive view must work seamlessly with **controller**, **keyboard**, and **mouse/trackpad** (`NSTrackingArea` hover + `mouseDown`).
- **Never** leave views without explicit **loading**, **empty**, and **error** states, or let loading indicators cause layout shifts in adjacent controls.
- **Always** use `Theme` color tokens and keep controller button glyphs (`ControllerGlyphs`) in sync with keyboard hints.

### 5. Legacy Testing Frameworks

- **Never** write new unit tests using `import XCTest` or `XCTAssert*` assertions unless testing UI (`XCUIApplication`).
- **Always** use Apple's `Testing` framework (`@Test`, `#expect`, `#require`).
