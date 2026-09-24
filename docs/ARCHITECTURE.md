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
| `NotchView.swift` | Shared notch shell, header, module dock, compact dashboard |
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

The development tools installed for syntax checking live outside this deliverable in the Windows working directory. They are not app dependencies and are not included in the ZIP.
