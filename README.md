<div align="center">

# OpenNotch

**The MacBook notch, the way Apple should have designed it.**

A free, open-source notch app for macOS. Music, calendar, tasks, timers, notifications and AI coding approvals live right in the notch, with no account, no subscription and no tracking.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)
![Version](https://img.shields.io/badge/version-0.9.9-orange)

![OpenNotch dashboard](docs/screenshots/dashboard.png)

</div>

## Why OpenNotch

The collapsed notch works like the iPhone's Dynamic Island. It quietly grows to show what's happening right now (a song, your next meeting, a timer, a volume change) and opens into a full set of tools when you hover over it.

- **Free and open source.** MIT licensed, with no paywalled features.
- **Private by default.** No account, telemetry or analytics. Your data stays on your Mac, and API keys go in the Keychain.
- **Lightweight.** About 0.1% CPU and 25 MB of memory while the notch is collapsed.
- **Native.** Built in SwiftUI and AppKit, with Liquid Glass, Reduce Motion support and eight languages.

## Features

| | |
|---|---|
| ![Media](docs/screenshots/media.png) | ![Calendar](docs/screenshots/calendar.png) |
| ![Todo](docs/screenshots/todo.png) | ![Weather](docs/screenshots/weather.png) |

**18 modules** you can reorder or hide:

| Category | Modules |
|---|---|
| Everyday | Dashboard, Media, Calendar, Todo, Notes, Weather |
| Focus and health | Pomodoro, Day Progress, Screen Time, Health (eye breaks) |
| Mac utilities | Shelf, Window Snap, Bluetooth, System Analytics, Notifications, Translation |
| Developers | Code Hosting (GitHub, GitLab, Bitbucket, Jira), AI Coding (Claude Code, Codex, Cursor beta) |

Highlights:

- **Now Playing from any app**, browsers included, with synced lyrics, AirPlay, scrubbing and a visualizer.
- **Live activities** in the collapsed notch: timers, music, your next meeting, battery and device connections.
- **Volume and brightness HUD** that shows in the notch instead of the macOS overlay.
- **AI coding approvals.** Allow or deny Claude Code and Codex tool calls from the notch, with the full command shown.
- **Drag and drop.** Drop files on the notch to shelve, AirDrop, zip or convert them, or drag windows to the top of the screen to snap them into zones.

## Install

OpenNotch isn't on the App Store yet, so you build it yourself. It takes about a minute and needs nothing beyond Apple's own tools.

**You need:** a Mac running macOS 14 Sonoma or later, and Xcode (or just its command-line tools: `xcode-select --install`).

```bash
git clone https://github.com/Tf11-06/OpenNotch.git
cd OpenNotch
bash scripts/build.sh
```

The script runs the tests, builds the app into `dist/OpenNotch.app` and shows it in Finder. Drag it into **Applications** and open it. You can also double-click **Build OpenNotch.command** instead of using Terminal.

> The app is signed locally rather than notarized by Apple. That's fine for running your own build; it just can't be passed around as a download yet.

## Using it

| Do this | To |
|---|---|
| Hover over the notch, or press **Control-Option-Space** | Open it |
| Press **Escape** or move the pointer away | Close it |
| Click an icon in the switcher under the notch | Change modules (drag icons to reorder) |
| Right-click the notch | Keep it open, open Settings, or collapse it |
| Use the menu bar icon | Open Settings, hide the notch, or quit |

Calendar, Reminders, AI Coding and music players each have a **Connect** button on their page in Settings. The [setup guide](docs/SETUP.md) covers every integration, where your data is stored, and troubleshooting.

OpenNotch also responds to links like `opennotch://open`, `opennotch://module/media` and `opennotch://settings`, so you can drive it from Shortcuts or Raycast.

## Documentation

- [Setup guide and troubleshooting](docs/SETUP.md)
- [Change log](docs/CHANGES.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Contributing](CONTRIBUTING.md) and [translating](docs/LOCALIZING.md)

## Contributing

Bug reports, translation fixes and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) to get started.

## License

[MIT](LICENSE). The bundled Now Playing helper, [mediaremote-adapter](Vendor/mediaremote-adapter/UPSTREAM.txt), is BSD-3-Clause.
