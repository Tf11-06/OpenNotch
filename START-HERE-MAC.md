# OpenNotch — Mac handoff

**Version 0.3.0 · September 14, 2026**

Prepared for your MacBook Pro with a physical display notch.

This folder contains the native SwiftUI/AppKit source, build scripts, tests, research and verification tools. It is an independent subscription-free implementation inspired by other notch apps' public UI. **It is a source preview, not a precompiled or runtime-verified Mac app.** Development took place on Windows; the first compilation and hardware test must happen on your Mac.

## 1. Get the project onto your Mac and build

1. Open the new GitHub repository on your Mac and copy its HTTPS clone URL. In Terminal, run `git clone <repository-url>` from a writable location such as Documents. The resulting `OpenNotch` folder contains the complete source and this handoff. If using the source ZIP instead, extract it and keep the entire `OpenNotch` folder together.
2. Keep the project folder somewhere permanent and writable, such as `Documents/OpenNotch`.
3. Open Xcode once and let it finish installing its components. In **Xcode → Settings → Locations**, select its Command Line Tools if the selection is empty.
4. Open Terminal. Type `cd `, drag the extracted `OpenNotch` folder into the Terminal window, and press Return. Then run:

   ```bash
   bash scripts/build.sh
   ```

The script runs the 22 core tests, builds a release executable for the current Mac's architecture, generates the app icon, creates `dist/OpenNotch.app`, signs it locally, checks that signature, and reveals the app in Finder. No third-party project packages are required. The build log records the actual macOS and Swift versions; use those rather than the previously reported OS version when diagnosing problems.

If the script stops, **the app is not ready yet**. Keep the log in `build-logs/` and fix the first compiler/test error before continuing. A successful grammar check on Windows does not imply a successful Xcode build.

You may double-click `Build OpenNotch.command` instead. The Terminal command above works even if file executable permissions were lost during transfer. `Package.swift` can be opened in Xcode for editing; use the build script's packaged `.app` for permission and login-item testing.

## 2. Launch and learn the controls

Open `dist/OpenNotch.app`. After the initial check, quit it, copy it into Applications, and open that copy. Use one installed copy for ordinary testing. Enable Launch at Login only after the app is in Applications and works reliably.

| Control | Action |
|---|---|
| Hover the notch from below | Opens after a short intent delay |
| Click the visible notch wings | Opens the panel |
| Control–Option–Space | Toggles the notch with keyboard focus |
| Floating icon dock | Selects a module |
| Command–1 through Command–9 | Selects a module while a notch window has keyboard focus |
| Escape / upper-right chevron | Collapses the notch |
| Pin | Keeps the panel open |
| Diagonal arrows in the right rail | Toggles extra vertical space |
| Gear / menu-bar icon | Opens Settings |
| Menu bar → Hide / Show Notch | Hides or restores the overlay |
| Menu bar → Quit OpenNotch | Quits and saves local state |

The panel should remain attached to the top edge while opening. Its contents appear after the surface starts expanding, and the separate module dock follows. Crossing the gap to the dock, typing, dragging, or using a menu should not accidentally close it. An explicit dismissal should not immediately reopen under a stationary pointer.

Start in **Settings → General** with a 940 pt dashboard width. Other modules open narrower. Try Reduce animation if you prefer immediate transitions. Choose the four launcher apps, timer sound/reveal behavior, and wellbeing goals here. **Modules** controls visibility and order; **Profiles** saves those module layouts and optionally switches them by hour. Profiles do not change macOS Focus modes.

## 3. First useful checks

Do these before connecting every service:

1. Create a note, type a few lines, switch modules and return. Trash and restore it. Quit/relaunch and check that the text remains.
2. Add and rename a local task. Complete it, enable Done to see it, then test trash/restore. Type a draft and change modules without submitting it; the draft should remain during that app session.
3. Set Work to one minute in Settings. Start the timer, pause/resume, and check the completion sound and reveal behavior. The next phase waits for you to start it.
4. Drop disposable files onto Shelf, open one, reveal it in Finder, and drag it back out. Removing a shelf entry must leave the original file untouched. Test copy/move/ZIP/conversion with disposable copies first.
5. Choose your own launcher apps. Create a profile from the current module selection, change the selection, and apply the saved profile.
6. Export a backup from **Settings → Data**. Read the remaining verification checklist at [docs/MAC-TEST.md](docs/MAC-TEST.md).

## 4. Connect the optional features

| Feature | Setup and practical limits |
|---|---|
| Calendar | Use Connect Calendar, then approve macOS access. Shows the next seven days and recognized meeting links. Event editing is not implemented. |
| Reminders | Use Connect Reminders. In Todo → Reminders, select a list, search, show completed items and optionally give a new reminder a due date. “All lists” adds to the system default list. Read-only lists cannot be modified. Local tasks remain separate. |
| Music / Spotify | Select the running player and enable integration in Settings → Connections. Approve Automation when requested. Test transport, the seek slider and elapsed time. Spotify artwork is supported; Apple Music artwork and browser media are not. |
| Window Snap | Select a window in another app before opening the notch. The first layout action requests Accessibility access. Return and retry after granting access. Undo last placement targets the same original window, not whichever app is now active. |
| Weather | Search for a city and choose the correct result. The chosen coordinates are saved locally; requests go to Open-Meteo. Switching units refetches the reading. |
| Bluetooth | Lists paired devices and connection state. Allow access if requested. Generic device battery readings and connection controls are not implemented. |
| Screen Time | Opt in under Settings → Data or from the module. Tracks active-app time while OpenNotch is running; it is not Apple's historical Screen Time database. |
| GitHub | Enter `owner/repository` and refresh. Private repositories require your own token in Settings. Only the first 50 open pull requests from one repository are shown. |
| Translation | Ollama is the default and needs a locally running model matching the model field. Optional OpenAI translation uses your own API key and account billing. Only submitted text is translated. |

Grant permissions for features you choose to use. To revise access, use System Settings → Privacy & Security. This app does not require disabling system security, SIP, or Gatekeeper. It is locally signed and is not notarized for public distribution.

## 5. Review the real native UI

After the build succeeds, run from the source folder:

```bash
bash scripts/capture-ui.sh
```

The script renders **43 native PNGs** and opens `build-logs/ui/index.html`. It includes every module at 760 and 940 pt, three collapsed activity states, a notice, roomy Notes, loaded Shelf, and five Settings tabs. The manifest records point and pixel dimensions. Settings captures show the visible portion of each scrolling tab; inspect the rest in the running app.

The gallery uses synthetic fixture data. It does not load your saved notes, read your calendar, query devices, or send translation/weather/GitHub requests. Two small synthetic text files are created under `build-logs/ui/fixture-files/` for the loaded Shelf image. **No native screenshots are pre-bundled**; this script still needs its first Mac run.

Inspect the images for clipped labels, overlapping controls, unreadable text and dock spacing. Click any image to view its full size. Compare Dashboard, Notes and Shelf with the linked public references in [docs/RESEARCH.md](docs/RESEARCH.md).

Then test the live panel on the physical notch. A centered screenshot window cannot prove hover timing, camera clearance, wallpaper blur, Spaces or fullscreen behavior. Follow [docs/UI-MOTION.md](docs/UI-MOTION.md), especially rapid leave/re-entry, crossing the dock gap, menus, text editing, reduced motion, different display scaling and sleep/wake.

## 6. Data, rebuilding and recovery

Local state lives at:

```text
~/Library/Application Support/OpenNotch/state.json
```

It contains notes, local tasks, file bookmarks, timer state, current-day usage/wellbeing counters, profiles and preferences. API keys live separately in Keychain. Native Calendar and Reminders remain in EventKit. Shelf bookmarks reference originals; a state backup is **not a backup of the files themselves**. Unsubmitted task/translation drafts survive module changes, but are not persisted across quitting.

Use **Settings → Data → Export local backup** before an upgrade. Quit OpenNotch before rebuilding or restoring data. The build script refuses to replace a running app. To update the Applications copy, quit it and copy the newly built `dist/OpenNotch.app` over it. Never run old and new normal instances together against the same data.

To restore a local backup manually: quit OpenNotch; use Finder → Go → Go to Folder to open the directory above; keep a copy of the existing `state.json`; copy your backup into that directory and name the copy `state.json`; then relaunch. There is no in-app import or merge UI. Credentials, native reminders and original shelf files are restored separately if needed.

New preferences are optional in the saved schema so older readable saves can still load. Unreadable data is copied to a uniquely named recovery file before defaults are used. If that recovery copy fails, saving pauses and the existing file is left untouched; fix the storage issue and restart. Do not delete the recovery files until your data has been recovered.

## 7. Troubleshooting and developer continuation

| Symptom | Next step |
|---|---|
| Build stops | Preserve the newest `build-logs/build-*.log`; fix its first error and rebuild. |
| No visible notch | Use the menu-bar icon or Control–Option–Space; check Hide / Show, display settings and the running app copy. |
| Permissions appear granted but a feature fails | Confirm the packaged app is running, inspect Privacy & Security for that app, and retry the feature. Include the exact error if it persists. |
| UI clips or opens in the wrong place | Record your Mac screen size, display scaling, connected displays and module. Include a screenshot or short animation recording. |
| Saved data is missing | Quit, preserve `state.json` and any `state-unreadable-*` files, then inspect the startup notice and backups before changing anything. |
| A file operation fails | Keep the original files and report the operation and error. Do not assume a partially completed copy is complete. |

Run `bash scripts/diagnose.sh` for tool/build metadata. Diagnostics exclude notes, tasks, credentials and calendar contents, but include build paths. Review logs before sharing them. Do not attach `state.json` as a routine bug report.

For a developer or coding assistant on the Mac, provide this folder and this continuation prompt:

> Continue OpenNotch 0.3.0 in this existing project. Read START-HERE-MAC.md, docs/ARCHITECTURE.md, docs/PARITY.md and docs/VALIDATION.md first. This source was authored on Windows; Swift grammar and archive checks passed, but no native compilation, XCTest execution, UI captures or integrations have been verified. Preserve local state and the bundle identifier io.opennotch.personal. Run bash scripts/build.sh, fix all native compile/test failures, then run bash scripts/capture-ui.sh and inspect the resulting 43 images. Verify the physical notch with docs/UI-MOTION.md and the feature flows in docs/MAC-TEST.md. Record actual pass/fail results, fix demonstrated problems, and update the validation record. Use synthetic or disposable test data. Keep missing integrations visible in the parity matrix; do not claim 1:1 equivalence from screenshots alone.

The largest remaining feature gaps are other-app notification handling, AI coding-agent adapters, broader media providers, a configurable dashboard widget grid, drag-triggered action/snap overlays, rich-text/cloud notes, and historical usage analytics. The exhaustive list is [docs/PARITY.md](docs/PARITY.md). The next priority is compiling and validating the existing native implementation on your Mac before expanding those integrations.
