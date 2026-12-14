# Contributing to nxLaunch

Thanks for your interest in contributing to **nxLaunch**!

## Reporting Issues

- Use the **Bug Report** or **Feature Request** templates in the **[Issues](https://github.com/LowRezBandit/nxlaunch/issues)** tab on GitHub.
- Include your macOS version, nxLaunch version, and controller model (if applicable).
- **Never** attach copyrighted game files, `prod.keys`, or unredacted personal file paths.

## Development Setup

- **Platform:** macOS 14.0+ (Apple Silicon `arm64`) with Xcode installed (`swiftc`, `actool`, `sips`, `iconutil`, `codesign`).
- **Lint & Format Tools:** Install `swiftformat` and `swiftlint` (required by CI):

```bash
brew install swiftformat swiftlint
```

Useful commands:

```bash
git config core.hooksPath .githooks # Enable local pre-commit lint/format hook
make                 # Build dist/nxLaunch.app (icons, Assets.car, Swift binary, ad-hoc codesign)
make run             # Build and launch dist/nxLaunch.app
make install         # Install to /Applications/nxLaunch.app
make test            # Run unit tests (swift test)
make clean           # Remove build/ and dist/
swiftformat --lint . # Check formatting against .swiftformat (run `swiftformat .` to auto-fix)
swiftlint lint       # Check lint rules against .swiftlint.yml
```

## Code & UI Standards

To keep the codebase fast, lightweight, and idiomatic:

- **AppKit & CoreAnimation:** Build UI with native `NSView` / `CALayer` / `CADisplayLink` rather than introducing heavy cross-platform or legacy wrappers.
- **Concurrency:** Use Swift Concurrency (`async`/`await`, `Task`, `@MainActor`) rather than `DispatchQueue.main.async` or completion-handler pyramids.
- **Input Parity:** Any new UI or navigation flow should work seamlessly with **controller**, **keyboard**, and **mouse/trackpad** inputs.
- **Safety & Error Handling:** Never use force-unwraps (`!`), `try!`, or force-casts (`as!`)—`.swiftlint.yml` enforces `force_unwrapping`, `force_try`, and `force_cast` as errors. Avoid empty `catch {}` blocks; handle errors explicitly and keep the launcher responsive.
- **Root-Cause Fixes Only:** Quick fixes, band-aids, `asyncAfter` timing hacks, `@unchecked Sendable`, `swiftlint:disable` overrides, and `TODO`/`FIXME`/`HACK`/`WORKAROUND` comments are banned in `Sources/` and `Tests/`.
- **Formatting & Linting:** Code formatting is governed by [`.swiftformat`](.swiftformat) and lint rules by [`.swiftlint.yml`](.swiftlint.yml) across `Sources` and `Tests`.

If you use an AI coding assistant, see [AGENTS.md](AGENTS.md) for the full list of repository rules.

## Pull Requests

1. Keep PRs focused on a single bug fix or feature.
2. Verify `swiftformat --lint .`, `swiftlint lint --strict`, `make test`, and `make` all pass cleanly with zero warnings or errors.
3. Describe the **why** behind your change and include screenshots or GIFs for UI updates.
