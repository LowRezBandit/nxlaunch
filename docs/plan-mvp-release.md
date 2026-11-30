# nxlauncher v1.0 MVP Release Plan

Handoff document outlining the features required to release `nxlauncher` to other `nxnative` macOS users.

---

## 1. Current Baseline

`nxlauncher` already provides a lightweight, zero-bloat AppKit + CoreAnimation TV-mode launcher:

- **Scoped scanning (`src/GameScanner.swift`):** Scans configured directories (max depth 2), resolves `.app` bundles, symlinks, and Finder aliases, and filters by `DMTitleID` when `only_nxnative` is enabled.
- **Controller & keyboard navigation (`src/ControllerInput.swift`, `src/AppDelegate.swift`):** Full D-Pad / stick / arrow navigation, dynamic controller glyphs and battery status, A/Return to launch (`--no-launcher` + `DM_FULLSCREEN=1`), Y/S for settings launch, X/R to rescan, shoulder buttons / Tab for sort mode, and grid layout cycling.
- **Process & power lifecycle (`src/GameLauncher.swift`, `src/AppDelegate.swift`):** Watches launched game exit to re-activate the launcher, releases icon caches while a game runs, and holds an `IOPMAssertion` display-sleep assertion while active.
- **State persistence (`src/State.swift`):** Persists last selected game, last played timestamps, sort mode (`Recent`, `A–Z`, `Z–A`), and grid layout (`5×4`, `4×3`, `3×2`) in `~/.config/nxlauncher/state.json`.

---

## 2. MVP Requirements (Must-Have for v1.0)

### 2.1 In-App Folder Picker & First-Run Onboarding
- **Gap:** `src/Config.swift` defaults to `~/Applications/nxnative` and requires manual editing of `~/.config/nxlauncher/config.json`. Other users store bundles in `/Applications`, external SSDs, or custom directories.
- **Scope:**
  - Add an in-app Settings / Library modal accessible via controller, keyboard, and mouse.
  - Integrate `NSOpenPanel` to add/remove scan directories and toggle `only_nxnative` without using a terminal.
  - Improve the empty-state UI to guide first-time users directly to adding a games folder.

### 2.2 macOS Distribution, Signing & Packaging
- **Gap:** `Makefile` builds `arm64`-only with ad-hoc signing (`codesign --force --sign -`) and outputs a raw `.app` bundle. Gatekeeper blocks or warns on unnotarized ad-hoc apps for external users.
- **Scope:**
  - Decide target architecture (`arm64`-only vs. Universal `arm64` + `x86_64`).
  - Add release packaging (`.dmg` or `.zip`, optionally a Homebrew Cask).
  - Sign with a Developer ID certificate and notarize via `notarytool` (or provide explicit Gatekeeper/quarantine instructions if distributing unsigned open-source builds).

### 2.3 Multi-Display / TV Selection & Screen Resilience
- **Gap:** `src/AppDelegate.swift` hardcodes `NSScreen.main` on launch and `window.screen ?? NSScreen.main` on activation.
- **Scope:**
  - Allow selecting a target display (e.g., external TV/monitor) and persist the preference in `LauncherState` or `LauncherConfig`.
  - Observe `NSApplication.didChangeScreenParametersNotification` to resize/reposition cleanly when a display is connected or disconnected.

### 2.4 Actionable Error & Permission Reporting
- **Gap:** `src/Config.swift` and `src/GameScanner.swift` use `try?` and silently fall back to defaults or empty results on malformed JSON or macOS TCC/folder permission denials.
- **Scope:**
  - Surface clear, user-facing error/status banners when `config.json` fails to parse or a configured directory cannot be read.
  - Handle macOS folder-access prompts gracefully for protected paths (e.g., `Desktop`, `Documents`, removable volumes).

### 2.5 Basic Mouse / Trackpad Support
- **Gap:** Interaction is currently controller + keyboard only.
- **Scope:**
  - Support click-to-select / double-click-to-launch on game tiles and clickable controls for Settings and Quit so users without a paired controller can complete initial setup.

### 2.6 Per-Game Hide / Ignore & Automatic Rescan
- **Gap:** Users keeping test builds, tools, or duplicate `.app` bundles in the same directory cannot hide entries, and adding/removing games requires manual `X` / `R` rescanning.
- **Scope:**
  - Add a "Hide from library" list (keyed by `LauncherState.key(for:)`) persisted in `state.json` (with an option in Settings to unhide).
  - Automatically rescan on app activation or via directory watching (`DispatchSource` / `FSEvents`).

---

## 3. Post-MVP Backlog (Defer Beyond v1.0)

- **Per-game launch overrides:** Custom default launch mode (settings window vs. `--no-launcher`), custom environment variables, or extra CLI arguments per title.
- **Library organization:** Favorites / pinned games and playtime tracking.
- **Custom artwork:** Per-game cover/banner image overrides beyond `AppIcon.icns`.
- **Controller remapping:** Swap A/B (Nintendo vs. Xbox layouts) and customize button bindings.
- **Auto-updates:** Sparkle integration or GitHub Releases update check.

---

## 4. Verification Checklist (When Implementing)

- Verify first-run launch with no `~/.config/nxlauncher/` directory present (onboarding + folder picker flow).
- Verify scanning across `/Applications`, `~/Applications/nxnative`, external volumes, symlinks, and Finder aliases.
- Verify malformed `config.json` and unreadable directory paths display clear status messages instead of failing silently.
- Verify external TV/monitor connect, disconnect, and game launch/exit return on secondary displays.
- Verify signed/packaged `.dmg` or `.zip` launches cleanly on a separate macOS machine without Xcode installed.
