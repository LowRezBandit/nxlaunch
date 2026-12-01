# Contributing to nxLaunch

Thanks for your interest in contributing to **nxLaunch**!

## Reporting Issues

- Use the **Bug Report** or **Feature Request** templates in the **[Issues](https://github.com/LowRezBandit/nxlaunch/issues)** tab on GitHub.
- Include your macOS version, nxLaunch version, and controller model (if applicable).
- **Never** attach copyrighted game files, `prod.keys`, or unredacted personal file paths.

## Development Setup

- **Platform:** macOS 14.0+ (Apple Silicon `arm64`) with Xcode installed (`swiftc`, `actool`, `sips`, `iconutil`, `codesign`).

Useful commands:

```bash
make          # Build build/nxLaunch.app (icons, Assets.car, Swift binary, ad-hoc codesign)
make run      # Build and launch build/nxLaunch.app
make install  # Install to /Applications/nxLaunch.app
make clean    # Remove build/
```

## Code & UI Standards

To keep the codebase fast, lightweight, and idiomatic:

- **AppKit & CoreAnimation:** Build UI with native `NSView` / `CALayer` / `CADisplayLink` rather than introducing heavy cross-platform or legacy wrappers.
- **Concurrency:** Use Swift Concurrency (`async`/`await`, `Task`, `@MainActor`) rather than `DispatchQueue.main.async` or completion-handler pyramids.
- **Input Parity:** Any new UI or navigation flow should work seamlessly with **controller**, **keyboard**, and **mouse/trackpad** inputs.
- **Safety & Error Handling:** Avoid force-unwraps (`!`), `try!`, and empty `catch {}` blocks; handle errors explicitly and keep the launcher responsive.

If you use an AI coding assistant, see [AGENTS.md](AGENTS.md) for the full list of repository rules.

## Pull Requests

1. Keep PRs focused on a single bug fix or feature.
2. Verify `make` builds cleanly with zero warnings or errors.
3. Describe the **why** behind your change and include screenshots or GIFs for UI updates.
