# OpenNotch

A native, subscription-free notch app for macOS, built with SwiftUI and AppKit. Inspired by other notch apps, with its own design, and with no license key, account or telemetry. The collapsed notch works like the iPhone's Dynamic Island. OpenNotch is an independent implementation: no other notch apps code, artwork or license mechanism is used.

**Status:** 0.6.4, in active development and not yet publicly released. Builds and runs natively on macOS 14 or later (developed on macOS 26, Apple silicon). 146 unit tests pass (`swift test`). Idle cost is about 0.1% CPU and 30 MB with the notch collapsed.

## What's in it

- **18 modules**: Dashboard, Media, Calendar, Todo, Notes, Pomodoro, Day Progress, Screen Time, Health, Weather, Shelf, Window Snap, Bluetooth, System Analytics, Translation, Code Hosting, AI Coding and Notifications. Reorder, hide and pin them from Settings, or drag the icons in the dock.
- **Live activities** in the collapsed notch: timer, Now Playing, next meeting (in 5m, Now, 42m left), battery, device connections and AI approvals, rotating in the order and style you choose.
- **Notifications and HUD**: recent notification banners appear as peeks and in a Notifications module, and the volume, mute and brightness keys can show in the notch instead of the macOS overlay.
- **Now Playing from any app**, browsers included, through the vendored [mediaremote-adapter](Vendor/mediaremote-adapter/UPSTREAM.txt) (BSD-3), with synced lyrics, AirPlay, scrubbing and a visualizer.
- **AI Coding**: Claude Code and Codex sessions (Cursor is in Beta); approve or deny tool calls from the notch with the full command or path shown.
- **Dashboard kit**: widgets, a launcher, quick toggles, quotes, profiles, and a camera mirror.
- **Health**: eye breaks, screen-time history and CSV or JSON export.
- **Code Hosting**: GitHub, GitLab, Bitbucket and Jira pull requests and issues, with credentials in the Keychain.
- **Notes** with Markdown formatting, dictation and send to Apple Notes.
- **Drop tiles** while dragging files (Shelf, AirDrop, Zip, To JPEG, Copy to, iCloud, Trash and more) and **drag-to-snap** window zones, including custom zones.
- **Native feel**: a real menu bar (Edit, Window), Liquid Glass or solid surfaces, Reduce Motion support, and eight languages.
- **Local and private**: no account, license key, telemetry or analytics. Update checks are opt-in.

## Build

Requires macOS 14 or later and Xcode's command-line tools. No third-party packages are downloaded.

```bash
bash scripts/build.sh
```

This runs the tests, builds a release binary and the Now Playing helper, creates `dist/OpenNotch.app`, signs it locally and reveals it in Finder. Quit OpenNotch before rebuilding. Copy the app to Applications before turning on Launch at Login. It isn't notarized for public distribution.

## Use

- Hover the notch, or press **Control-Option-Space**. **Escape** closes it.
- Pick modules from the list on the right or the dock underneath; drag a dock icon to reorder it. Right-click the notch for Keep open, Settings and Collapse.
- Connect Calendar, Reminders, Claude Code, Codex and players from each module's page in Settings.
- Check efficiency yourself with `bash scripts/benchmark-idle.sh OpenNotch 60`.

## Project layout

```
Sources/NotchCore/    Tested library: state, models, policies, parsers (no UI)
Sources/OpenNotch/    The app: SwiftUI views, AppKit window, system services
Tests/NotchCoreTests/ Unit tests for NotchCore
Resources/            Info.plist, entitlements, localization (.strings)
Vendor/               mediaremote-adapter (BSD-3)
scripts/              Build, benchmark, capture, localization tools
docs/                 Setup, architecture, checklists and change log
```

## Deep links

`opennotch://open`, `close`, `toggle`, `settings`, `module/<name>`, `profile/<name>` and `eyebreak`.

## Docs

- [Setup and troubleshooting](docs/SETUP.md)
- [Architecture](docs/ARCHITECTURE.md) and [change log](docs/CHANGES.md)
- [Mac test checklist](docs/MAC-TEST.md), [motion checks](docs/UI-MOTION.md) and [validation results](docs/VALIDATION.md)
- [Feature coverage](docs/PARITY.md), [other notch apps reference measurements](docs/*-REFERENCE.md) and [research notes](docs/RESEARCH.md)
- [Adding a language](docs/LOCALIZING.md)

## License

MIT, see [LICENSE](LICENSE). The bundled Now Playing helper (`Vendor/mediaremote-adapter`) is BSD-3-Clause.
