# OpenNotch

A native, subscription-free notch app for macOS, built with SwiftUI and AppKit. Inspired by other notch apps, with its own design, and with no license key, account or telemetry. The collapsed notch works like the iPhone's Dynamic Island. OpenNotch is an independent implementation: no other notch apps code, artwork or license mechanism is used.

**Status:** 0.5 builds and runs natively on macOS 26 (Apple silicon). All tests pass (`swift test`). Idle cost is about 0.05% CPU and 25 MB with the notch collapsed. OpenNotch is still in active development.

## What's in it

- **17 modules**: Dashboard, Media, Calendar, Todo, Notes, Pomodoro, Day Progress, Screen Time, Health, Weather, Shelf, Window Snap, Bluetooth, System Analytics, Translation, Code Hosting and AI Coding.
- **standard shell**: per-module widths, a module list on the right, a detached dock, and header buttons specific to each module.
- **Live activities** in the collapsed notch: timer, Now Playing, next meeting, battery, device connections and AI approvals, rotating with your choice of order, interval and transition.
- **Now Playing from any app**, browsers included, through the vendored [mediaremote-adapter](Vendor/mediaremote-adapter/UPSTREAM.txt) (BSD-3). Shuffle, repeat, AirPlay, scrubbing, bars or waveform visualizer.
- **AI Coding**: Claude Code and Codex sessions; approve or deny tool calls from the notch (the full command or path is always shown); "Always" saves one exact Bash command for Claude Code; new sessions open the Claude or Codex app (or Terminal, in Settings), and recent sessions resume in Terminal.
- **Drop tiles** while dragging files (Shelf, AirDrop, Zip, To JPEG, Copy to, iCloud, Trash and more) and **drag-to-snap** window zones.
- **Sidebar Settings** with a page per module, behavior options (hover delay, activation, close mode, animation style, hide speed, hide the menu bar) and Reset to Defaults.
- **Deep links**: `opennotch://open`, `close`, `toggle`, `settings`, `module/<name>`.

## Build

Requires macOS 14 or later and Xcode's command-line tools. No third-party packages are downloaded.

```bash
bash scripts/build.sh
```

This runs the tests, builds a release binary and the Now Playing helper, creates `dist/OpenNotch.app`, signs it locally and reveals it in Finder. Quit OpenNotch before rebuilding. Copy the app to Applications before turning on Launch at Login. It isn't notarized for public distribution.

## Use

- Hover the notch, or press **Control-Option-Space**. **Escape** closes it.
- Pick modules from the list on the right or the dock underneath. Right-click the notch for Keep open, Settings and Collapse.
- Connect Calendar, Reminders, Claude Code, Codex and players from each module's page in Settings.
- Check efficiency yourself with `bash scripts/benchmark-idle.sh OpenNotch 60`.

## Docs

- [Mac handoff and setup](START-HERE-MAC.md)
- [Mac test checklist](docs/MAC-TEST.md) and [motion checks](docs/UI-MOTION.md)
- [other notch apps reference measurements](docs/*-REFERENCE.md) and [feature parity](docs/PARITY.md)
- [Validation results](docs/VALIDATION.md) and [architecture](docs/ARCHITECTURE.md)

## License

MIT, see [LICENSE](LICENSE). The bundled Now Playing helper (`Vendor/mediaremote-adapter`) is BSD-3-Clause.
