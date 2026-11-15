# Contributing to OpenNotch

Thanks for helping out. Bug reports, translation fixes and pull requests are all welcome.

## Reporting a bug

Open an issue with your macOS version, Mac model, what you did and what happened. If the build failed, attach the newest `build-logs/build-*.log`. `bash scripts/diagnose.sh` collects tool and build details that help too. Issues are public, so look over a log before you paste it: it contains your home folder path (which shows your macOS user name) and, if you sign with an Apple Development certificate, its name and team ID. Replace those if you'd rather not share them. Please don't attach `state.json`, since it holds your notes and tasks.

For security problems, follow [SECURITY.md](SECURITY.md) instead of opening an issue.

## Development setup

You need Xcode 26 or later (the app builds against the macOS 26 SDK and runs on macOS 14 or later). There are no third-party packages to install.

```bash
swift test              # run the unit tests
bash scripts/build.sh   # test, build and package dist/OpenNotch.app
```

Quit OpenNotch before rebuilding; the build script won't replace a running copy.

## Project layout

```
Sources/NotchCore/     Tested library: state, models, policies, parsers (no UI)
Sources/OpenNotch/     The app: SwiftUI views, AppKit window, system services
Tests/NotchCoreTests/  Unit tests for NotchCore
Resources/             Info.plist, entitlements, localization (.strings)
Vendor/                mediaremote-adapter (BSD-3-Clause)
scripts/               Build, benchmark, capture and localization tools
docs/                  Setup, architecture, change log and development checklists
```

[ARCHITECTURE.md](docs/ARCHITECTURE.md) explains what each file is responsible for.

## Guidelines

- **Keep logic testable.** Put state, parsing and policy code in `NotchCore` with a unit test; keep `OpenNotch` for views and system APIs.
- **Stay light.** The collapsed notch should idle near 0.1% CPU and 25 MB. Check with `bash scripts/benchmark-idle.sh OpenNotch 60`.
- **No new dependencies** without discussing it in an issue first.
- **Preserve user data.** New settings should be optional fields so older saves still load.
- **Screenshots** should come from `bash scripts/capture-ui.sh` (sample data) or a capture of OpenNotch's own window, never a full-screen capture.
- **Never copy code or assets from other notch apps.**
- Add a line to [CHANGES.md](docs/CHANGES.md) for anything a user would notice.

Before a larger UI change, run through the [Mac test checklist](docs/development/MAC-TEST.md) and the [motion checks](docs/development/UI-MOTION.md).

## Code of conduct

Everyone taking part is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Translations

See [LOCALIZING.md](docs/LOCALIZING.md) to fix a translation or add a language.
