> [!WARNING]
> **This is the `OpenNotch-Touch` branch: EXPERIMENTAL and UNTESTED on real touch hardware.** Nobody has tried it on a touchscreen Mac. For the regular app, use [`main`](https://github.com/Tf11-06/OpenNotch/tree/main). Read [TOUCH.md](TOUCH.md) before building; the install steps below clone `main`, not this branch.

<div align="center">

# OpenNotch

**The MacBook notch, the way Apple should have designed it.**

OpenNotch turns the notch into a Dynamic Island for your Mac. Your music, calendar, to-dos, timers, notifications and agentic coding approvals live right at the top of the screen, one hover away.

Free and open source. No account, no subscription, no tracking.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)
![Version](https://img.shields.io/badge/version-1.0.0-orange)

![OpenNotch dashboard](docs/screenshots/dashboard.png)

</div>

## How it works

- **At rest**, the notch looks like a normal notch and stays out of your way.
- **When something happens**, it grows a little to show it: the song that's playing, your next meeting, a running timer, a volume change, AirPods connecting, or Claude Code waiting for approval.
- **When you hover over it**, it opens into a full panel. A switcher underneath lets you jump between modules.

| | |
|---|---|
| ![Media](docs/screenshots/media.png) | ![Calendar](docs/screenshots/calendar.png) |
| ![Todo](docs/screenshots/todo.png) | ![Weather](docs/screenshots/weather.png) |

## What's inside

OpenNotch has 18 modules. Turn on the ones you want and drag them into your own order.

| Module | What it does |
|---|---|
| **Dashboard** | Your home screen: widgets, an app and Shortcuts launcher, quick toggles, profiles and a camera mirror |
| **Media** | Now Playing from any app, browsers included, with synced lyrics, AirPlay, scrubbing and a visualizer |
| **Calendar** | Week, month and list views, a live "in 5m / Now / 12m left" countdown and one-click join links |
| **Todo** | Quick tasks with due dates and filters, or your Apple Reminders |
| **Notes** | Markdown notes with checklists, dictation and Send to Apple Notes |
| **Weather** | Current conditions, hourly and 7-day forecasts over an animated-looking sky |
| **Pomodoro** | A focus timer that keeps counting in the collapsed notch |
| **Day Progress** | How much of your day (or workday) is left |
| **Screen Time** | Which apps you used today, tracked only on your Mac |
| **Health** | Water and movement tracking, plus timed eye-break reminders |
| **Shelf** | A place to park files while you drag them between apps |
| **Window Snap** | Drag a window to the top of the screen and drop it into a layout, including zones you draw |
| **Bluetooth** | Connected devices with battery levels for AirPods, Beats and Magic accessories |
| **System Analytics** | CPU, GPU, memory, network, disk and temperature |
| **Notifications** | Your recent notification banners, collected in one list |
| **Translation** | Quick on-device translations with Apple's built-in Translation (macOS 15+, no key or account) |
| **Code Hosting** | Your pull requests and issues from GitHub, GitLab, Bitbucket and Jira |
| **Agentic Coding** | Claude Code and Codex sessions, with Allow and Deny right in the notch (Cursor in beta) |

**Also built in:**

- **Drop tiles.** Drag files toward the notch and drop them on Shelf, AirDrop, Zip, To JPEG, **To PDF** (images, text, Office and iWork files), Copy to, iCloud or Trash.
- **Volume and brightness HUD** in the notch instead of the macOS overlay.
- **Liquid Glass or solid** surfaces, a custom accent color, and Reduce Motion support.
- **Eight languages:** English, Spanish, French, German, Brazilian Portuguese, Italian, Japanese and Simplified Chinese.
- **Works without a notch.** On an external display it shows as a small pill you can move and resize.

## Install

OpenNotch is distributed as source only, with no prebuilt downloads, so you build it yourself. It takes about a minute and uses only Apple's own tools.

**You need** a Mac on macOS 14 Sonoma or later to run it, and Xcode 26 or later to build it (the app uses the macOS 26 SDK, with fallbacks for older systems).

```bash
git clone https://github.com/Tf11-06/OpenNotch.git
cd OpenNotch
bash scripts/build.sh
```

The script runs the tests, builds `dist/OpenNotch.app` and shows it in Finder. Drag it into **Applications** and open it. If you'd rather not use Terminal for the last step, double-click **Build OpenNotch.command** instead.

To update later, quit OpenNotch, run `git pull`, then run the build script again.

No Apple Developer account is needed. The script signs with your own Apple Development certificate if you have one, and otherwise signs ad-hoc (macOS then asks for permissions again after each rebuild).

## Getting started

| Do this | To |
|---|---|
| Hover over the notch, or press **Control-Option-Space** | Open it |
| Move the pointer away, or press **Escape** | Close it |
| Click an icon in the switcher under the notch | Change modules (drag icons to reorder) |
| Press **Command-1** to **Command-9** while it's open | Jump to a module |
| Right-click the notch | Keep it open, open Settings, or collapse it |
| Click the menu bar icon | Open Settings, hide the notch before screen sharing, or quit |

Everything works out of the box except features that need a macOS permission. Each one has a **Connect** button on its page in Settings, and macOS asks once:

| Feature | Asks for |
|---|---|
| Calendar, Todo with Reminders | Calendars, Reminders |
| Window Snap, Notifications, volume HUD | Accessibility (the HUD also needs Input Monitoring) |
| Weather "Use my location" | Location |
| Camera mirror | Camera |
| Agentic Coding | Nothing. It adds hooks to Claude Code or Codex (and, if you turn on Claude Code limits, sets OpenNotch as its status line), keeping a backup of your settings |

You can also control OpenNotch from Shortcuts, Raycast or Terminal with links like `opennotch://open`, `opennotch://module/media`, `opennotch://profile/work` and `opennotch://eyebreak`.

## Touchscreen MacBook Pro (experimental, untested)

Apple's new MacBook Pro has a touchscreen and replaces the camera notch with a Dynamic Island. OpenNotch hasn't been tested on one, and Apple hasn't published the Island's size or the values macOS reports for it, so support may be broken or not work as intended. Nothing changes unless you turn on **Settings > Displays > Touch Layout**, which keeps a tappable handle visible, enlarges buttons to 36 pt, adds a Close button and turns off close-on-mouse-leave. If you have one of these Macs, **Copy Report** in the same section copies what your displays report; please attach it to an issue. Setup, known gaps and how to report are in [TOUCH.md](TOUCH.md); research is in [docs/touch-island-research.md](docs/touch-island-research.md).

## Privacy

OpenNotch has no account, analytics or telemetry. Notes, tasks and settings stay in `~/Library/Application Support/OpenNotch/`, and API tokens go in your Keychain. It only goes online for features you use (the full list is in the [privacy policy](PRIVACY.md)):

- **Weather** asks [Open-Meteo](https://open-meteo.com) for your city's forecast.
- **Lyrics** (off by default) sends the song's title and artist to [LRCLIB](https://lrclib.net).
- **Update checks** (off by default) ask GitHub for the newest release once a day.
- **Code Hosting** talks only to the services you add, and sends each token only to its own address.
- **Translation** runs on your Mac with Apple's Translation framework.

## Learn more

- [Setup guide and troubleshooting](docs/SETUP.md): every integration, backups and fixes for common problems
- [Change log](docs/CHANGES.md): what's new in each version
- [Architecture](docs/ARCHITECTURE.md): how the code is organized
- [Privacy policy](PRIVACY.md) and [security policy](SECURITY.md)
- [Contributing](CONTRIBUTING.md) and [translating](docs/LOCALIZING.md)

Bug reports, translation fixes and pull requests are welcome.

## License

OpenNotch is [MIT licensed](LICENSE). It bundles [mediaremote-adapter](Vendor/mediaremote-adapter/UPSTREAM.txt) (BSD-3-Clause) to read Now Playing from any app; see [third-party notices](THIRD_PARTY_NOTICES.md).

OpenNotch is an independent project and isn't affiliated with or endorsed by Apple. MacBook, macOS and Dynamic Island are trademarks of Apple Inc. Claude and Claude Code are trademarks of Anthropic, and Codex, ChatGPT and OpenAI are trademarks of OpenAI; OpenNotch works with them but isn't affiliated with or endorsed by either company.
