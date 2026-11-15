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
- [ ] Every module opens at its own width with every module in the switcher below.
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
- [ ] **(V7)** Agentic Coding: Connect Claude Code, run a session, approve a tool call from the notch, try "Always" once (it adds the exact command to `~/.claude/settings.json`; a backup is kept next to it), launch and resume from the list.
- [ ] Weather: search a city, °C and °F, refresh from the dashboard.
- [ ] Translation (auto-detect and a chosen source, language-pack download prompt on first use, swap, copy); the Dictation mic.

## Added in 0.6.0

- [ ] Settings > Notifications: turn on, allow Accessibility, then send yourself a notification (Messages, Mail or a Reminders alert). A peek shows; clicking it opens the app. Turn the app off in the list and confirm it stops.
- [ ] Settings > Live Activities > Replace the Volume and Brightness HUD: press volume up/down/mute and brightness up/down. The macOS overlay does not appear, the notch shows a bar. (Not testable without physical keys.)
- [ ] Health > This Week shows the chart; Export writes a CSV. Settings > Health > Eye Breaks > Preview shows the overlay; Esc closes it.
- [ ] Dashboard: change a launcher button to a web address and to a Shortcut; pick four quick toggles; add the Quote widget. In Shortcuts, make "When Focus turns on: Open URL opennotch://profile/Work".
- [ ] Code Hosting: add a GitHub repo, and a GitLab or Bitbucket one with a token; try Review requested. Jira needs email:api-token.
- [ ] Notes: select text and press Bold, tick a checkbox in Preview, press the mic (Dictation), and Send to Apple Notes (allow Automation once).
- [ ] Copy and paste work in a note, in Settings fields and in the Todo input.
- [ ] Spaces and full-screen: switch Spaces and open a full-screen app; the notch stays put and hover-opens. Sleep the Mac and wake it; it still opens.

## Added in 0.7 to 0.9

- [ ] The switcher under the notch shows every module you turned on; drag an icon to reorder it (the order matches Settings > Layout). Turn a module off in Layout: the switch slides, then its row moves down.
- [ ] Media with real album art: the player takes on the artwork's colors. Calendar: switching days glides the selection, and the current or next event shows a live "in 20m / Now / 12m left" chip.
- [ ] Weather: the °C / °F switch in the header changes the temperature and the wind unit; Hourly / 7 Days switch in the header.
- [ ] System Analytics: the Temp tile shows a sensible number (about 30 to 60 °C at idle).
- [ ] Settings > Privacy > Hide from Screenshots and Screen Recording: take a screenshot and start a screen share (Zoom, Meet or Teams) and see whether the notch is left out.
- [ ] Settings > General > Accent Color: click the color-wheel swatch, drag around the wheel, and confirm the notch and Settings follow; pick one of the five again and confirm it returns.
- [ ] Settings looks right on every page (sidebar selection, icon colors, switches, pickers).

## Reporting a problem

Send the build log for compiler errors. For visual issues, send a capture of OpenNotch's window only, plus your display scaling and the steps. Don't share `state.json`: it holds notes, tasks, file paths and app usage.
