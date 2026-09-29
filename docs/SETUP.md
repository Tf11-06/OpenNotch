# OpenNotch: Mac handoff

**Version 0.6.4**

OpenNotch is a native, subscription-free notch app for MacBooks with a display notch, built to match other notch apps' look and behavior. It compiles and runs natively; all tests pass. It is still in active development; checks that need a person at the Mac are in [MAC-TEST.md](MAC-TEST.md).

## 1. Build and install

1. Clone the repository somewhere permanent, such as `~/Documents`.
2. Open Xcode once so it finishes installing components.
3. In Terminal, from the project folder:

   ```bash
   bash scripts/build.sh
   ```

   The script runs the tests, builds the app and the Now Playing helper, creates `dist/OpenNotch.app`, signs it locally, verifies the signature, and reveals it in Finder. It won't replace a running copy, so quit OpenNotch first. Logs go to `build-logs/`.
4. Copy `dist/OpenNotch.app` to Applications and open that copy. Turn on Launch at Login in Settings > General only after it works from Applications.

It needs no third-party packages, paid developer account or security changes, and isn't notarized for public distribution.

## 2. Controls

| Control | Action |
|---|---|
| Hover the notch | Opens after the hover delay (Settings > Interaction) |
| Click the notch | Opens it (the only way in Hover + Click mode) |
| Control-Option-Space | Opens or closes with keyboard focus |
| Escape | Closes |
| Module list (right edge) or dock (below) | Switches modules; drag a dock icon to reorder it |
| Command-1 to Command-9 | Switches modules while the notch has focus |
| Round header buttons | Module actions: search, add, refresh, views, info |
| Diagonal arrows | More room (Media: compact player) |
| Right-click the notch | Keep open, Settings, Collapse |
| Menu bar icon | Open, Settings, Hide / Show Notch, Quit; shows the timer or "Approve" |
| `opennotch://…` | `open`, `close`, `toggle`, `settings`, `module/<name>`, `profile/<name>`, `eyebreak` |

## 3. Connect what you use

| Feature | Setup |
|---|---|
| Calendar and Reminders | Settings > Calendar (or Todo): Connect, then approve. Week, month and list views, search, join links. Tasks can use Apple Reminders through the check button in the Todo header. |
| Media | Works with any app that shows in macOS Now Playing, browsers included, with no permission. Apple Music or Spotify mode (Settings > Media) uses Automation instead. |
| AI Coding | Connect Claude Code or Codex in the module or Settings > AI Coding. This adds OpenNotch hooks to `~/.claude/settings.json` or `~/.codex/hooks.json` (a private backup of the original is kept next to it); for Codex, trust the hooks once with `/hooks` in Codex. Approvals appear in the notch with the full command; "Always" (Claude Code, exact Bash commands only) saves an allow rule. New sessions open the desktop app or Terminal (Settings > AI Coding); resume uses Terminal. |
| Window Snap and Snap Zones | Needs Accessibility. Drag any window by its title bar to the top of the screen and release over a layout. |
| Weather | Search a city in the Weather module; data comes from Open-Meteo. |
| Bluetooth | Lists paired devices. Once Bluetooth access is allowed, connections and disconnections show in the collapsed notch. |
| Screen Time | Opt in from the module or Settings > Privacy. Tracks active-app time locally while OpenNotch runs. |
| Translation | A local Ollama model by default; optional OpenAI key in Settings > Translation (stored in Keychain). |
| Code Hosting | Add GitHub, GitLab, Bitbucket or Jira sources in Settings > Code Hosting; tokens go in the Keychain. |

## 4. Check it

- `bash scripts/capture-ui.sh` renders every module and state from sample data into `build-logs/ui/` and opens a review page.
- [UI-MOTION.md](UI-MOTION.md) covers hover, motion and hold behavior on the physical notch.
- [MAC-TEST.md](MAC-TEST.md) is the full checklist.
- `bash scripts/benchmark-idle.sh OpenNotch 60` measures idle cost; leave the Mac untouched while it runs.

## 5. Data, rebuilding and recovery

Local state is at `~/Library/Application Support/OpenNotch/state.json`: notes, local tasks, Shelf bookmarks, timer, today's usage and wellbeing counts, profiles and preferences. API keys are in Keychain; calendar data stays in EventKit. Shelf bookmarks point at the original files, so a state backup doesn't back up the files themselves.

Export a backup from Settings > General before upgrading. To restore by hand: quit OpenNotch, keep a copy of the current `state.json`, copy the backup into that folder as `state.json`, and relaunch. New settings are optional fields, so older saves still load. Unreadable data is copied aside before defaults are used; if that copy fails, saving pauses and the original file is left untouched.

## 6. Troubleshooting

| Symptom | Next step |
|---|---|
| Build stops | Keep the newest `build-logs/build-*.log` and fix its first error. |
| No notch visible | Use the menu bar icon or Control-Option-Space, and check Hide / Show Notch. |
| A granted permission doesn't work | Make sure the packaged app is the one running, check Privacy & Security, and retry. |
| UI clips or sits in the wrong place | Note the module, display scaling and connected displays; capture OpenNotch's window only. |
| Saved data is missing | Quit, keep `state.json` and any `state-unreadable-*` files, and read the startup notice before changing anything. |

`bash scripts/diagnose.sh` collects tool and build metadata only. Don't share `state.json` in bug reports.

## 7. Continuing development

Continuation prompt for a developer or coding assistant on the Mac:

> Continue OpenNotch 0.6.4. Read docs/ARCHITECTURE.md, docs/PARITY.md and docs/MAC-TEST.md first. Every change must build (`bash scripts/build.sh`), pass `swift test`, be compared against docs/*-REFERENCE.md using captures of OpenNotch's own window only, keep the idle benchmark near 0.1% CPU and 25 MB, and be committed with its TODO item ticked. Never copy other notch apps code or assets. Preserve local state and the bundle identifier io.opennotch.personal.
