# Unreleased

- **`bash scripts/build.sh --install`.** Installs the built app into Applications, opens it and removes the copy in `dist/`, so a rebuild no longer leaves a second OpenNotch behind. Plain `bash scripts/build.sh` works as before.

---

# Version 1.0.1

- **Fewer device peeks.** Headphones and speakers are now shown when this Mac starts playing audio to them, not every time they link to it, which AirPods do over and over while playing from a phone. Other devices are announced at most once every 15 minutes.

---

# Version 1.0.0

- **Privacy policy is complete.** It now lists the agent session files, Shortcuts names, launch scripts, Apple city lookup and Spotify artwork requests. Conduct reports have a private route.
- **Drag to reorder to-dos.** Drag tasks into your own order; Settings > Todo has a Sort by Due Date switch to go back. More notch animations respect Reduce Motion.
- **No more duplicate Codex approvals in auto mode.** When Codex's auto-reviewer handles a thread, OpenNotch hands the request back to Codex instead of showing it in the notch.
- **Adjustable hover delay.** Settings > Interaction now has a slider from instant to 1 second, with a Custom button next to the presets, so skimming past the top of the screen doesn't have to open the notch.
- **Translation checks its language packs first.** If a pack is missing, macOS offers the download or the message says where to get it; the source language is detected by OpenNotch so the notch stays open while a translation runs.
- **Removed Connect claude.ai.** It read an unofficial page with your session cookie, which is more access than a notch app should ask for. Claude Code limits still work through the status line.
- **Translation needs no key or account.** It now uses Apple's on-device Translation (macOS 15+) instead of Ollama or an OpenAI key; macOS may download a language pack the first time. The Ollama and OpenAI settings are gone.
- **Usage limits at the top of Agentic Coding.** Shows Codex's 5-hour and weekly usage with reset times, read from Codex itself (OpenNotch asks your own `codex app-server`, with older Codex versions falling back to the numbers in `~/.codex/sessions`). Claude Code only gives its limits to its status line, so its row has a **Show limits** button that sets OpenNotch as the status line in `~/.claude/settings.json` (a status line you already have keeps running and is restored when you turn it off). Pro and Max plans only.
- **AI Coding is now called Agentic Coding** everywhere, in all languages.
- **To PDF drop tile.** Drop images, text and code files, or Office and iWork documents (exported through their own apps), and OpenNotch turns them into PDFs in the background, with progress for each file.
- **Liquid Glass shows through on hover.** The glass surface now looks the same when the notch opens on hover as it does after a click, without taking keyboard focus from your app.
- **Italian and Portuguese work again.** A stray quote had made both translations unreadable, so the app fell back to English. A test now checks every language file.
- **Approval cards show every argument of MCP tool calls.** Before, a call to a tool OpenNotch didn't know showed only one field (such as its `description` or `query`), so other arguments could be approved without being seen. Built-in tools like Bash and Edit keep their short form.
- **README and docs** rewritten for public release, with a new CONTRIBUTING guide.

---

# Version 0.9.9

- **Claude's questions no longer open an approval.** When Claude Code asks you a question (the AskUserQuestion prompt), the notch now shows a compact "Claude Code has a question for you" card with an Open chat button, and the menu bar says "Question". Clicking it opens the Claude app; nothing is answered from the notch, and the request goes straight back to Claude so it asks in its own chat. Real tool approvals still get Allow / Deny.
- **Open chat jumps to the exact conversation** (via Claude's `claude://code/continue` link), and the notch closes after you click it, or by itself after 8 seconds if the pointer isn't on it, instead of staying open.
- **The pencil on a to-do now works.** Renaming focuses the field, Return or clicking away saves, Esc cancels.
- **The calendar always opens on today**, not on the last day you browsed to.
- **More room under the camera.** Content now starts a little lower below the notch so the first row no longer feels cramped against it.

---

# Version 0.9.8

- **The mirror starts more reliably.** It builds a fresh camera input every time (so a camera that was replugged, woken from sleep or handed back by another app is picked up), reports "running" only once the session really is running, retries a few times if it doesn't, and recovers if the camera stops under it. If it still can't start, it says so with a Try Again button instead of showing a blank screen.

---

# Version 0.9.7

- **Bluetooth peeks no longer repeat.** A device is announced when it connects, then stays quiet while it bounces (duplicate or rapid reconnect callbacks); it is announced again only after being gone for a minute. A "Disconnected" peek shows only for a connect that was announced. Devices already connected at launch are never announced. Each device also keeps a single disconnect observer.

---

# Version 0.9.6

- Agentic Coding now uses a laptop icon (the switcher, its header, the dashboard widget and the empty state) instead of sparkles.

---

# Version 0.9.5

- **Custom accent color.** Settings > General > Accent Color keeps the five palettes and adds a color-wheel swatch: click it and the system color panel opens on its wheel; the whole app follows as you drag. Text on the accent switches between a dark shade and white depending on how light your color is.

---

# Version 0.9.4

- **New app icon** to match the new look: a black island with the accent line along its lower edge, three tiles, and the switcher below on a soft accent glow.
- Mac checklist updated for everything since 0.7.

---

# Version 0.9.3

- **System temperature.** System Analytics has a Temperature tile: the average CPU/SoC die temperature, the hottest sensor, and macOS's thermal state (Normal, Warm, Hot, Critical). It follows the °C / °F setting. It uses the same private sensor service the system tools use, needs no permission, and is only read while the System module is open. On Macs without those sensors it shows N/A and the thermal state. The panel is a little wider to fit nine tiles.

---

# Version 0.9.2

- Turning a module off in Settings > Layout now lets the switch finish sliding before the row moves down.

---

# Version 0.9.1

- **Turning a module off in Settings > Layout is animated.** Its row slides down into the dimmed group (and back up when turned on) instead of jumping, and the switcher under the notch resizes smoothly to match.

---

# Version 0.9.0

- **Weather:** a °C / °F switch in the module header (new installs follow your region, and wind switches between km/h and mph), Hourly / 7 Days moved to the header too, and the conditions and forecast sit in frosted tiles on the sky.
- **Collapsed notch and peeks:** the accent identity (timer, music, HUD bar), rounded-square peek icons, and numeric transitions on the timer and levels.
- **Eye-break screen:** a soft accent glow, a counting-down number and a capsule Skip button.
- **Consistency:** softer tile corners everywhere, the Shelf drop area is a tile, System tiles animate, key caps in Settings use the system font, and empty states use the accent button.
- README now has screenshots.

---

# Version 0.8.1

A polish pass.

- **Fixes:** the dashboard header no longer squashes its weather chip on narrow panels, and the date tile no longer truncates the time. The Health header no longer crowds its controls. Notifications are tiles like everything else.
- **Settings, sleeker:** a translucent accent selection in the sidebar with a hairline edge, tighter rows, a lit top edge on each group, glowing accent pickers, a soft accent glow in the page background and a larger, tighter page title.

---

# Version 0.8.0

Every module and Settings share one design language.

- **Modules:** Todo, Notes, Pomodoro, Day Progress, Screen Time, Health and Code Hosting now use soft tiles like the Dashboard. Tasks get a Reminders-style completion circle, due time on the right and hover feedback. Health and Code use the accent segmented control. Translation's language pickers use normal case.
- **Settings** is styled after System Settings: a translucent sidebar with colored icon tiles and an accent selection pill, grouped rows with a colored icon each, and no title text in the window bar.

---

# Version 0.7.2

Dashboard, Media and Calendar redesigned in a native Apple style.

- **Type:** SF Pro throughout (no rounded fonts), tabular numerals, and numeric transitions on times and countdowns.
- **Dashboard:** each cell is a soft tile that brightens under the pointer. The date tile carries a wash of the accent, and the Now Playing tile takes on the artwork's colors.
- **Media:** the player is tinted by the artwork (a few-pixel wash, no blur filter), the timeline is accent-colored, and the transport controls sit in a capsule with an accent play button.
- **Calendar:** a large date for the selected day, a week strip whose selection glides between days, event tiles with a calendar-color edge, and the current or next event highlighted with a live "in 20m / Now / 12m left" chip.
- Animations use springs and stand still with Reduce Motion.

---

# Version 0.7.1

- **The switcher is the way to change modules.** It shows every module you turn on, in your order, and scrolls if there are more than fit. The "more" menu, the pinned-modules list, the Show Switcher switch and the header title's drop-down are gone.
- Settings > Layout now leads with the **Switcher** list (drag to reorder, switch to hide); the separate Switcher page was removed. Dragging icons in the notch changes the same order.

---

# Version 0.7.0

OpenNotch gets its own look and navigation.

- **No more side rail.** Modules are reached from the **switcher** under the notch (your pinned modules, with a menu at its end for the rest) and from a **menu on the header title**, so content gets the full width. The dock is now called the switcher in Settings; Show Switcher turns it off and the title menu still reaches every module.
- **New visual identity.** The current module's symbol appears in the accent color beside every title. Header buttons are rounded squares with a hairline edge and an accent fill for modes that are on. The selected module in the switcher is an accent pill. The panel's lower edge carries a soft accent line. The expand button moved into the header.
- The About page and README no longer name other apps; reference notes are kept out of the repository.

---

# Version 0.6.4

- **Reorder the dock.** Drag any icon in the dock under the open notch sideways: it follows the pointer, the others slide aside, and it settles in place. Settings > Dock has the same drag list, and the dock keeps its own order separate from the sidebar.
- **Show Dock switch** in Settings > Dock hides the dock under the open notch (on by default) for people who prefer the module list alone.
- **Hide from Screenshots and Screen Recording** switch in Settings > Privacy (off by default). The notch, menu-bar cover, peeks and eye-break overlay are left out of captures. Best effort: some screen-sharing apps on macOS 15+ can still capture them.
- Repository cleanup: setup guide moved to docs/SETUP.md, README refreshed, stray build files no longer tracked.

---

# Version 0.6.3

- The collapsed notch shows a calendar event as "in 5m" beforehand, "Now" for its first five minutes, then "42m left" until it ends.

---

# Version 0.6.2

- **Volume and brightness HUD** now asks for Input Monitoring as well as Accessibility (macOS requires both to take over media keys), checks silently instead of re-prompting every minute, and says what is missing.
- The camera mirror always opens in the tall (expanded) view.
- Cursor is labeled Beta in Settings and the Agentic Coding menu.

---

# Version 0.6.1

September 28, 2026.

- **Reorder and hide modules.** Settings > Layout > Modules lists every module: drag a row's handle: it lifts and follows the pointer while the others slide out of the way, then settles into place (shown modules first, hidden ones dimmed below), or right-click for Move Up / Move Down. The switch hides or unhides a module; its data is kept.

---

# Version 0.6.0

September 28, 2026. Notifications, a volume and brightness HUD, and more from the Later list.

- **Notifications module (off by default).** Settings > Notifications: turn on "Show Notifications" and grant Accessibility. OpenNotch reads the banners Notification Center draws (macOS has no API for other apps' notifications, so this is what a screen reader does): a peek with the sender's icon when a banner arrives (click it to open the app), and a list of the last 30 in the new Notifications module. Nothing is written to disk or sent anywhere, apps can be switched off individually, and "Show Message Text" off shows only the app name (useful when sharing your screen). Replying still happens in the app that sent it.
- **Volume and brightness HUD (off by default).** Settings > Live Activities: the volume, mute and brightness keys show in the notch instead of the macOS overlay (needs Accessibility; Shift + Option makes quarter steps). Volume changed from the menu bar or an app shows too. Brightness works on the built-in display; other displays keep the macOS behaviour. It uses DisplayServices, a private framework, loaded only while this is on. Idle cost is nil: the key tap only wakes for media keys and the audio listener for changes.
- **Health.** *This Week* view with a 7-day water chart, totals, and a streak; history is kept for about four months. Export to CSV or JSON. **Eye breaks** (Settings > Health): a soft overlay after 20, 30, 45 or 60 minutes of active use (idle for a minute restarts the count) with a countdown; Esc or Skip closes it, finishing it logs a movement break. `opennotch://eyebreak` triggers one.
- **Dashboard.** Launcher buttons can open an app, a web address or run a **Shortcuts** shortcut. The Quick toggles widget is configurable from a gallery (Keep Awake, Keep Notch Open, File Shelf, Settings, Dark Mode, Mute, Sleep Display, Screen Saver, Mirror). New **Quote of the day** widget (original lines, click for another). **Focus modes:** a Shortcuts automation "When Focus turns on" can open `opennotch://profile/<name>` to switch profiles.
- **Code Hosting.** Several sources at once: GitHub and Bitbucket pull requests, GitLab merge requests (gitlab.com or self-hosted), Jira issues assigned to you. Filter by All, Review requested (of you) or Mine. Credentials live in the Keychain and are sent only to their own host; self-hosted addresses must be https.
- **Notes.** A formatting bar (bold, italic, heading, list, checklist, quote, code), Preview with tickable checkboxes, Dictation, and *Send to Apple Notes* (creates the note once, then updates it). Notes stay plain Markdown text.
- **Now Playing helper.** OpenNotch checks that the perl-based helper works (macOS only lets Apple-signed programs read Now Playing). If it can't run, "Any app" falls back to Music or Spotify through AppleScript, and Settings > Media says why.
- **Feels like a Mac.** The standard menus exist now (⌘, Settings, ⌘W, ⌘Q, ⌘Z, ⌘C, ⌘V, ⌘A, Dictation and Emoji in Edit), so copy and paste work in notes, to-dos and Settings. After the Mac wakes or a Space changes, the notch re-checks its position. Settings pages share one look (the Profiles section was restyled; buttons no longer wrap).
- Localized: all new text is translated into the seven languages. MIT license added.
- `OPENNOTCH_STATE_DIR` points a run at a scratch folder (for testing without touching your data). 139 tests. Idle unchanged: 0.08% CPU, 29 MB.

---

# Version 0.5.3

September 28, 2026. Accessory batteries, an hourly forecast, media options and shortcuts.

- **AirPods and accessory battery.** The Bluetooth module shows each connected device's level: left and right buds and the case for AirPods and Beats, one level for Magic Keyboard, Mouse, Trackpad and headphones. Anything at 20% or below is orange.
- The connect peek fills in the levels a moment after the device connects ("L 92% · R 88% · Case 61%"), and the collapsed notch shows the lowest level while the connect flash lasts.
- **Low battery.** A one-time peek when a connected accessory drops to 20%; it re-arms once the device charges past 25%.
- Battery gauges in peeks and the collapsed notch are drawn to the real level (the macOS 27 battery symbols ignore tint at small sizes).
- **Hourly weather.** The Weather module switches between the next 8 hours (condition with night symbols, temperature, chance of rain when 20% or more) and 7 days. Times are the forecast location's own.
- **Use my location** in Weather follows the Mac's location (city-level, asks for Location access once, a fresh fix at most every 30 minutes and only when the forecast refreshes). Picking a city turns it off.
- **Media options.** Settings > Media > Apps lists the apps you've played from; turn one off to keep it out of the notch. *Hide When Paused* drops a track after a minute paused. Apple Music mode now shows the cover.
- **Shortcut recorder.** Settings > Keyboard Shortcuts: click a shortcut and press keys. Actions: open/close (default ⌃⌥Space), next and previous module, pin the notch open, and snooze (an hour with no peeks or hover-opening; click still opens). It refuses shortcuts without ⌃, ⌥ or ⌘, warns about clashes and about combos another app owns.
- **Surface options.** Settings > Layout > Surface: Solid or Glass (real Liquid Glass on macOS 26 and later; the camera band stays solid black), glass depth, accent tint, gradient reach and a clear bottom edge. The default is exactly the old look.
- **Displays.** Settings > General > Displays: pick which display hosts the notch. On displays without a camera notch, nudge the pill sideways and set its width.
- **Weather sky and header.** The Weather module gets a sky behind it (gradient, sun or moon glow, stars, soft clouds, rain streaks or snowflakes, drawn once, no animation, all original artwork), and the dashboard header shows the current temperature next to the profile. Both can be turned off in Settings > Weather.
- **Languages.** OpenNotch now speaks Spanish, French, German, Brazilian Portuguese, Italian, Japanese and Simplified Chinese. A first-launch chooser picks the language (change it any time in Settings > General > Language; a restart applies it). Translations are AI-written and unreviewed by native speakers; `docs/LOCALIZING.md` explains how to fix one or add a language. Anything untranslated shows in English.
- **Update checker (off by default).** Settings > General > Updates: turn on "Check for Updates" and OpenNotch asks GitHub once a day for the newest release (nothing else is sent), or press Check Now. No telemetry; without it OpenNotch never phones home.
- **Custom snap zones.** Settings > Snap Zones > Custom Zones: draw a rectangle on a miniature screen (snaps to a 5% grid), name it, and it joins the drag-to-snap tiles. Up to six.
- **Synced lyrics (opt-in).** Settings > Media > Show Lyrics: the full player shows the line being sung and the next one, from LRCLIB. Off by default; turning it on sends each song's artist, title and length to lrclib.net (once per song).
- **Camera mirror.** A camera button in the dashboard header shows a live mirror in place of the dashboard. The camera runs only while it is showing (it closes when the notch closes) and nothing is recorded; macOS asks for Camera access the first time.
- **Cursor (untested).** Agentic Coding can connect to Cursor's hooks (`~/.cursor/hooks.json`): shell and MCP approvals from the notch, prompts, file edits and completions. Cursor shows up only when it is installed. Built from Cursor's documented hook format and fixture tests; not yet verified against a live Cursor.
- Efficient: levels are read on connect, when the Bluetooth module opens, and every 10 minutes only while an accessory with a battery is connected (about 0.04 s of CPU per read). Idle unchanged: 0.03% CPU. 59 tests.

---

# Version 0.5.2

September 28, 2026. Deferred review fixes and a lighter open notch.

- **Open notch about 10x cheaper at rest** (1.8% to 0.2% CPU). The clock now ticks once a minute unless seconds are on screen (running timer, playing media in Media, a break session); pointer sampling runs only while a hover delay counts down, slowly while the pointer is away from an open notch, and not at all otherwise.
- **Safe rollback.** An older build reading data saved by a newer one skips choices it doesn't know (a new module, widget or animation) instead of resetting all notes, todos and settings. Unknown dashboard slots fall back to that slot's default.
- **Music and Spotify** shuffle and repeat are read back from the player on every refresh, so a failed toggle never shows the wrong state. Now Playing only reflects a tap once the command was sent.
- **Hook settings.** Connecting or "Always allow" re-reads `~/.claude/settings.json` / `~/.codex/hooks.json` just before saving and starts over if an agent changed it meanwhile.
- 56 tests. Idle 0.03-0.05% CPU, 26 MB.

---

# Version 0.5.1

September 28, 2026. macOS 27 check and quieter notifications.

- Verified on macOS 27 (Xcode 27, Swift 6.4): builds, 52 tests pass, notch geometry correct, idle about 0.07% CPU.
- Peeks are a single slim line under the camera and stay 2-3.5 seconds; device and charger flashes in the collapsed notch last 3 seconds; in-app notices 3.5 seconds.
- A finished timer now shows a quick peek instead of opening the whole notch (Settings > Pomodoro > Open the Notch brings the old behavior back).

---

# Version 0.5

September 25, 2026. First native Mac release from the `mac-bringup` branch: built, run and hands-on tested on macOS 26 (Apple silicon).

- **Runs on the Mac.** Native build and packaging (`scripts/build.sh`), UI capture gallery, idle benchmark; collapsed-notch, launch-deadlock and layout bugs from the first Mac run fixed.
- **Dynamic notch.** Hidden behind the camera when idle; compact width fits the live activity (timer, music, approval, meeting, battery, device) with rotation; peek cards for a new track, device, charger, agent finished, timer and meeting. Smoother open (deferred spring, pinned dock), two-finger swipe between modules.
- **Own design.** Accent color setting (Mint, Sky, Rose, Amber, Lavender), rounded numerals, hairline tiles, consolidated headers, content inset past the shoulders.
- **Agentic Coding.** Claude Code and Codex: sessions, approvals from the notch with the full request shown, narrow "Always" rules, new sessions in the desktop app or Terminal, resume in Terminal.
- **Modules.** Calendar week/month/list with paging and search, Todo date filters and due dates, Notes panes, Pomodoro reorder and dial, Media visualizer/compact player/AirPlay, System Analytics (GPU, per-core, swap, network, disk), drop-time action tiles, drag-to-snap, Bluetooth watch, redesigned Settings.
- **Pre-merge review.** gstack `/review` with specialists, red team and Claude + Codex adversarial passes; security, correctness and idle-cost fixes. 52 tests. Idle about 0.05% CPU, 23-25 MB.

---

# Version 0.3

September 14, 2026. Source preview for Mac compilation and testing.

- Added the root Mac handoff covering transfer/build, initial use, optional services, validation, backup/restore, troubleshooting and developer continuation.
- Added a Profiles settings tab: create, rename, delete, replace and apply layouts; schedule profiles by hour with deterministic rollover and tie handling.
- Added four configurable dashboard launcher apps, adjustable wellbeing goals, timer sound presets and optional completion reveal.
- Added Reminders list selection, search, completed items, due dates for new reminders and read-only list protection.
- Added one-level window-snap undo that retains the original window and geometry. Failed geometry reads now report an error instead of assuming a zero origin.
- Added local backup export and stronger recovery: never overwrite an unreadable save if its recovery copy cannot be created. Normalize duplicate/empty module sets and invalid defaults safely.
- Added an original icon generated on the Mac and clearer build-failure logging. Keychain deletion failures now report correctly; repository paths are normalized and invalid responses reported; local translation has more time for model startup.
- Expanded the native gallery to 43 images: every module at two widths, six extra states, and five Settings tabs. Preview mode blocks automatic weather/device/system reads. The gallery opens as a local HTML page.
- Added six core tests, bringing the authored suite to 22. All 21 Swift files pass the Windows grammar parser; native compilation, tests, captures and integrations remain unexecuted here.

---

# Version 0.2

September 13, 2026. Native source preview; Mac compilation and runtime verification pending.

## Appearance and motion

- Rebuilt the flush-top silhouette with concave shoulders, rounded lower corners, translucent lower shading and a fine lower outline.
- Replaced dashboard cards with four divider-separated columns and two rows. Added the native Reminders summary and routed its click to the correct task list.
- Centered the header's camera clearance independently of the title and controls. Added a narrow side rail and a more-room toggle.
- Set the dashboard default to 940 pt; other modules open narrower. Notes now has a compact dot-marked list and a rounded editor. Shelf has a dashed drop region sized for its shorter panel.
- Kept the module dock separate from the panel, with a selection capsule, hover feedback and pressed states.
- Separated transparent window sizing from the animated visible surface. Opening grows the available window first; closing shrinks it only after animation settlement. Rapid re-entry invalidates obsolete close work.
- Added 140 ms hover intent, a 320 ms leaving grace period, a 10 pt approach region and protection for the dock gap, menus, drags, sheets and editing. Explicit dismissal suppresses reopening until the pointer leaves.
- Hover opening avoids taking keyboard focus. Escape and module shortcuts are scoped to notch windows so Settings keeps its own keyboard behavior.
- Reduced Motion disables spring/reveal/press animations, including the app's manual preference.

## Usability and reliability

- Task and translation drafts, translation choices, selected notes and file-operation busy state survive module changes.
- Notes now offer trash, restore, 30-day retention and actual saving/saved/error status.
- Local tasks support renaming, showing completed tasks and dated completions. Failed native Reminders additions preserve the entered text. Refreshes requested during an EventKit fetch trigger a second fetch.
- Media gets a seek slider, interpolated elapsed time, paused-time stability, track-end clamping and guards against obsolete artwork/metadata responses after player or control changes.
- Weather remembers the chosen coordinates, refreshes stale readings on return, keeps displayed units tied to the readings, and refetches when the preference changes. Incomplete current data produces an error instead of invented zero values.
- GitHub displays the repository associated with the loaded results, even when the input has since changed.
- Shelf resolves current filenames and marks unavailable files. Copy/move refuses destinations inside the source folder. Image conversion works off the UI thread and protects the source even when paths resolve through symlinks.
- Keep Awake publishes its current state and clears it when the helper exits. Idle timer checks no longer schedule needless state writes each second.

## Verification support

Added nine XCTest cases, bringing the core suite to 16. Added `scripts/capture-ui.sh` and an isolated fixture mode that renders 14 native screenshots on the Mac. Both are authored and unexecuted on this Windows host. The 17 Swift files pass the grammar parser; that does not establish SDK compatibility or runtime correctness.

This iteration improves the existing implementation.
