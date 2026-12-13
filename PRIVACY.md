# Privacy policy

*Last updated: December 13, 2026*

OpenNotch runs on your Mac. It has no accounts of its own, no analytics, no crash reporting and no telemetry, and the project operates no server that receives your data. The developer never receives anything you do in the app.

This page lists what OpenNotch stores, what it reads, and every place it can connect to. It is written for the version in this repository; if a release changes any of it, this file changes in the same release.

## What stays on your Mac

- **Notes, tasks, timers, Shelf bookmarks, profiles, usage counts and settings** live in `~/Library/Application Support/OpenNotch/` (mainly `state.json`). Exporting a backup in Settings > General writes a copy wherever you choose.
- **Tokens and passwords you add** (GitHub, GitLab, Bitbucket, Jira) are stored in your macOS Keychain, readable only when your Mac is unlocked and never copied to another device.
- **Agent approvals** use a local socket file in the same folder (permissions `0600`). Claude Code's, Codex's and Cursor's hook payloads are forwarded to OpenNotch on your Mac only, with large tool output removed.
- **Terminal launch scripts.** Opening an agent session in Terminal writes a small script (the project folder and the command) to `~/Library/Caches/OpenNotch/launch/`; old ones are removed on the next launch.
- **Screen Time** (off until you opt in) counts how long each app is in front, locally.

## What OpenNotch reads, and why

macOS asks you before each of these. You can turn any of them off in System Settings > Privacy & Security.

| Access | Used for | Leaves your Mac? |
|---|---|---|
| Calendars and Reminders | Upcoming events, join links, countdowns, to-dos | No |
| Location | Weather for "Use my location" (otherwise you pick a city) | The coordinates go to Apple to look up the city name, and to Open-Meteo for the forecast |
| Agent files (Claude Code, Codex, Cursor) | To list recent sessions (project folder, branch and session ID) it reads the start of session files in `~/.claude/projects` and `~/.codex/sessions`. When Codex asks for approval, it reads `~/.codex/.codex-global-state.json` to see whether Codex's auto-reviewer handles that thread. Connecting an agent edits its settings or hooks file | No |
| Shortcuts | The names of your shortcuts, so you can add one to the launcher | No |
| Camera | Live mirror while the notch shows it. Nothing is recorded or saved | No |
| Bluetooth | Names and battery levels of your paired devices | No |
| Accessibility and Input Monitoring | Window Snap, the volume and brightness HUD, and showing Notification Center banners in the notch (it reads the banners on screen; it does not read other apps' data) | No |
| Automation (Apple Events) | Controlling Music or Spotify, Send to Apple Notes, and exporting Office or iWork files to PDF | No |
| Now Playing | Track, artist and artwork from any app, through the bundled mediaremote-adapter helper | No, except the lyrics lookup below |
| Files you drop | The Shelf, Zip, To JPEG, To PDF and Copy to tiles act on files you drop, on your Mac | AirDrop, iCloud and Copy to move files where you tell them |

## Where OpenNotch connects

Only for features you use. Nothing else is sent.

| Feature | Service | What is sent |
|---|---|---|
| Weather | [Open-Meteo](https://open-meteo.com) | The city name you search, and the latitude and longitude of the place (your location if you chose "Use my location"), to get a forecast |
| City name for your location | Apple (MapKit / Core Location) | Your coordinates, only with "Use my location" |
| Spotify artwork (only when Spotify is the chosen player) | Spotify's image server | A request for the cover address Spotify reports for the current track |
| Dictation | Apple | OpenNotch only starts macOS dictation; macOS handles the audio under your dictation settings |
| Lyrics (off by default) | [LRCLIB](https://lrclib.net) | The song title and artist |
| Update check (off by default) | GitHub (`api.github.com`) | A request for the latest release, once a day |
| Code Hosting | GitHub, GitLab, Bitbucket or your own GitLab or Jira address | Your token, to list your pull requests or issues. A token is only ever sent to the address it was saved for, over HTTPS |
| Translation | None | Translation runs on your Mac with Apple's Translation framework. macOS may download a language pack the first time |
| Codex usage | None from OpenNotch | OpenNotch starts your own `codex app-server` to read your plan usage, using Codex's own sign-in. What Codex does with it is covered by OpenAI's terms |
| Claude Code limits (opt-in) | None | A status line hook saves only the `rate_limits` numbers Claude Code gives it |

## Control and deletion

Quit OpenNotch and delete `~/Library/Application Support/OpenNotch/` to remove all local data. Remove entries named `io.opennotch.personal` from Keychain Access to remove saved tokens. Settings > Agentic Coding can remove the hooks and the status line OpenNotch added to Claude Code and Codex (a backup of your original files is kept next to them).

## Children

OpenNotch isn't directed at children and collects no personal information from anyone.

## Changes and contact

Changes to this policy appear in this file's history. Questions: open an issue at https://github.com/Tf11-06/OpenNotch/issues. For security problems, follow [SECURITY.md](SECURITY.md).
