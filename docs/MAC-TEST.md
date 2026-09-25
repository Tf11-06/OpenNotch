# Mac test checklist

For a MacBook with a notch on macOS 14 or later. Items marked **(V#)** are the verification items tracked during development.

## Build

- [ ] `bash scripts/build.sh` succeeds (quit OpenNotch first; the script refuses to replace a running copy).
- [ ] `swift test` passes.
- [ ] The app opens from `dist/OpenNotch.app`, the menu bar icon appears, and Settings opens.
- [ ] Idle cost with the Mac untouched: `bash scripts/benchmark-idle.sh OpenNotch 60` reports roughly 0.05 to 0.2% CPU, about 25 MB, and 0% for helpers.

## Notch

- [ ] Collapsed: flush with the top edge, nothing behind the camera, and the idle row (module icon, battery) visible at rest.
- [ ] Live activities rotate when several are active (timer plus music), and approvals take over. Settings > Live Activities changes order, interval and transition.
- [ ] Every module opens at its own width with the module list on the right and the dock below.
- [ ] Follow [UI-MOTION.md](UI-MOTION.md) for hover, motion and hold behavior.
- [ ] The menu bar icon shows the running timer, or "Approve" while Claude Code or Codex waits.
- [ ] Deep links: `open "opennotch://module/media"`, `opennotch://close`, `opennotch://settings`.
- [ ] Hide / Show Notch before screen sharing.

## Data

- [ ] Tasks: add with and without a due date, filter by Day / Overdue / Upcoming / No date, complete, trash, restore, relaunch.
- [ ] Notes: create, search from the header, trash, restore, relaunch.
- [ ] Pomodoro: Edit durations, drag rows to reorder, run a short timer through completion.
- [ ] Export a backup from Settings > General.

## Permissions and integrations

- [ ] **(V1)** Calendar and Reminders: connect, see real events (week, month, list, search), complete a test reminder.
- [ ] **(V2)** Music or Spotify mode in Settings > Media: transport, seek, shuffle and repeat.
- [ ] Now Playing from a browser (Any app mode): artwork, scrubbing, AirPlay picker.
- [ ] **(V3)** Accessibility: Window Snap module layouts, and drag-to-snap from the top of the screen.
- [ ] **(V4)** Bluetooth: device list, and a connect or disconnect shows briefly in the collapsed notch.
- [ ] **(V5)** Drop tiles with disposable files: Shelf, Zip, To JPEG, Copy to, Trash (check the Trash), AirDrop, iCloud.
- [ ] **(V6)** Two displays, Spaces, fullscreen apps, sleep/wake, reduced motion.
- [ ] **(V7)** AI Coding: Connect Claude Code, run a session, approve a tool call from the notch, try "Always" once (it adds the exact command to `~/.claude/settings.json`; a backup is kept next to it), launch and resume from the list.
- [ ] Weather: search a city, °C and °F, refresh from the dashboard.
- [ ] Translation with a local Ollama model; the Dictation mic.

## Reporting a problem

Send the build log for compiler errors. For visual issues, send a capture of OpenNotch's window only, plus your display scaling and the steps. Don't share `state.json`: it holds notes, tasks, file paths and app usage.
