# Architecture

The project uses Swift Package Manager with zero third-party app dependencies and a macOS 14 deployment floor. Build with the current Xcode toolchain in Swift 5 language mode.

| Component | Responsibility |
|---|---|
| `NotchCore/Models.swift` | Codable state, modules, DST-aware day progress, timer state machine |
| `NotchCore/StatePolicy.swift` | Saved-state normalization, schedule resolution, safe preference defaults |
| `NotchCore/Interaction.swift` | Pure hover-intent state machine, layout metrics, playback clock |
| `App.swift` | AppKit lifecycle, pointer timer, global hotkey, menu tracking, settings window |
| `NotchWindowController.swift` | Per-screen panel envelope, presentation geometry, hit regions, animation settlement |
| `NativeGallery.swift` | Native view captures using isolated in-memory fixtures |
| `Store.swift` | Main-actor state, atomic persistence, one-second clock, low-frequency sampling, shelf bookmarks |
| `NotchView.swift` | Shared notch shell, header, module switcher, compact dashboard |
| `ProductivityViews.swift` | Media, agenda, tasks, notes, focus, day, usage and health |
| `UtilityViews.swift` | Files, weather, window placement, devices, system, translation and GitHub |
| `CalendarService.swift` | EventKit authorization, event/reminder loading and mutations |
| `MediaService.swift` | Bounded subprocess execution and Music/Spotify Automation |
| `SystemServices.swift` | Mach/IOKit metrics, paired Bluetooth devices, Accessibility window placement |
| `NetworkServices.swift` | Open-Meteo, GitHub, Ollama/OpenAI and Keychain access |
| `SettingsView.swift` | Modules, launcher selection, goals, credentials, backups and login registration |
| `ProfileSettingsView.swift` | Profile editing, module-set capture and scheduled hours |
| `scripts/generate-icon.swift` | Original vector icon rendered into an iconset on the Mac |

## State and lifecycle

`Store` and all UI-facing services are main-actor isolated. Nontrivial subprocesses and folder copies run away from the UI thread. JSON writes are debounced by 400 ms and atomic; quit forces a flush. An unreadable or unsupported state file is copied to a uniquely named backup before defaults are used. If that recovery copy fails, storage writes pause for the session so the original cannot be overwritten. Known preferences are normalized without dropping otherwise readable local notes. Backups can be exported from Settings; importing is a documented manual operation. The app is not sandboxed; the local build is ad-hoc signed.

The timer stores an absolute deadline, paused remaining duration and frozen session length. A completed work phase updates the session count once and leaves the next phase paused. An active process owns the “caffeinate” helper; it is terminated on quit and also watches the app PID.

Pointer intent is sampled at 30 Hz while awake and visible; the monitor computes small rectangles and only publishes changes at transitions. The transparent panel grows before SwiftUI animates the surface, and shrinks after settlement with a generation guard. Moving between modules keeps draft state in Store.

The UI clock is one second. Active app time and media sample every five seconds when enabled. System metrics sample every five seconds while expanded, otherwise about every thirty seconds. Calendar refreshes on EventKit changes and once per minute. Paired-device reads are user-triggered. Weather refreshes a previously selected location on module entry when stale or when units change; other external HTTP requests are user-triggered. There is no telemetry or update checker.

## Data boundaries

Local notes, tasks, bookmarks, current-day wellbeing counters, usage counters, timer, weather coordinates and preferences live in `~/Library/Application Support/OpenNotch/state.json`. Calendar and Reminders data remain in EventKit, without being serialized into that file. GitHub and OpenAI credentials use Keychain. Weather city queries/coordinates go to Open-Meteo; GitHub reads go to GitHub; Spotify artwork comes from the player-reported HTTPS URL. Optional OpenAI translation sends only submitted text and translation instructions to OpenAI. Ollama calls use local loopback.

Profiles contain module lists and an optional daily start hour. Equal-hour schedules use the later profile; manual profiles are excluded. Launcher choices use bundle identifiers. New optional preference fields preserve decoding of older saves. Snap undo retains the original AX window reference and geometry; it never guesses a different target window.

EventKit list selection uses Apple's [calendar retrieval API](https://developer.apple.com/documentation/eventkit/retrieving-events-and-reminders) and checks each calendar's [modification permission](https://developer.apple.com/documentation/eventkit/ekcalendar/allowscontentmodifications) before changing a reminder.

## Added in 0.5

- **Dynamic notch.** `NotchPresentation` tracks the live `CollapsedActivity` (compact wing width per activity), hover, peeks and the open state. `NotchWindowController` grows the window before a spring starts (a deferred open/peek on the next run-loop turn, cancellable by `generation`) and shrinks it after the spring settles. Peeks come from `Store.showPeek`, fed by media, Bluetooth, power, agent and calendar publishers.
- **Coding agents.** `OpenNotch --agent-hook [codex]` is the hook client for Claude Code and Codex. It forwards each event over a 0600 Unix socket in Application Support; permission requests hold the connection open until the notch answers, hands back, or the agent cancels (detected with `poll`). `AgentHookConfig` (NotchCore, unit-tested) builds and removes only OpenNotch's handlers and the narrow "Always" rules.
- **Theme.** `Theme` holds the tokens (five accent palettes, tile and pane radii, rounded numerals); the notch and Settings rebuild when the accent changes.
- **Idle cost.** Collapsed, nothing polls: timers tick only while something visible changes, media arrives as a stream, power and Bluetooth arrive as notifications, and the media helper's watchdog waits on a pipe. `scripts/benchmark-idle.sh` measures the app and its helpers.

## Added in 0.6

- **NotchCore** gained the pure, tested pieces: `NotificationFeed` (banner parsing), `HUDKeys` (media-key decoding and steps), `HealthHistory` and `EyeBreakClock`, `DashboardKit` (launcher, quick toggles, quotes), `CodeHosting` (GitHub, GitLab, Bitbucket, Jira), `NoteMarkdown` and `EventCountdown`.
- **NotificationService** watches the Notification Center process with an `AXObserver` (event-driven, no polling). Banners feed a 30-item in-memory list and a peek; nothing is written to disk.
- **HUDService** takes over the volume, mute and brightness keys with a `CGEventTap`, only while enabled and permitted (Accessibility and Input Monitoring, checked silently). Volume changes arrive from CoreAudio listeners.
- **Module order.** `Preferences.modules` is the module order and the switcher shows all of them (`dockModules` is unused and only kept so old saves decode). The drag list in Settings > Layout and the switcher's own icons edit the same order. The switcher is the only navigation besides keyboard shortcuts and deep links; there is no side rail. `StatePolicy.move` does the reordering.
- **MainMenu** installs the Edit and Window menus so copy, paste and dictation work in an accessory app.
