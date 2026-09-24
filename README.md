# OpenNotch

A native, subscription-free macOS notch utility built with SwiftUI and AppKit. This is an independent **0.3 source preview**, ready for its first Mac compilation and hardware test. It is **not yet a verified, feature-complete other notch apps replacement**.

The supplied source includes 16 modules: Dashboard, Media, Calendar, Todo, Notes, Pomodoro, Day Progress, Screen Time, Health, Weather, Shelf, Window Snap, Bluetooth, System Monitor, Translation, and Code Hosting.

**Start with [the Mac handoff](START-HERE-MAC.md)** after cloning the repository or transferring this folder. It covers installation, feature setup, backup/restore, visual checks and a continuation prompt for a developer on the Mac.

## Build on your Mac

1. Clone the GitHub repository onto your Mac. If using the source ZIP instead, extract it and keep the `OpenNotch` folder together.
2. Open Xcode once to finish installing its components. In **Xcode → Settings → Locations**, select its Command Line Tools if none are selected.
3. Open Terminal, type `cd `, drag the extracted `OpenNotch` folder into Terminal, and press Return.
4. Run:

   ```bash
   bash scripts/build.sh
   ```

   Alternatively, double-click **Build OpenNotch.command**. If its executable permission was lost during transfer, use the Terminal command above.

The script runs 22 core tests, builds a release executable for your Mac's architecture, creates `dist/OpenNotch.app`, signs it locally, verifies the signature, and reveals it in Finder. Build logs are saved in `build-logs/`. It does not download project dependencies or change your system security settings.

Open `dist/OpenNotch.app` to launch. Copy it to Applications before enabling Launch at Login. A paid Apple Developer account is not needed for this local build. The app is not notarized for public distribution.

You can also open `Package.swift` in Xcode to inspect and edit the source. **Use the packaged `.app` for permission and login-item testing**, since running the bare Swift executable does not reproduce the bundle environment.

## Use it

- Hover or click the notch; **Control–Option–Space** also opens it.
- Select modules from the floating icon dock. **Escape** collapses the panel.
- Click the pin to keep it open. Right-click the notch or use its menu-bar icon for Settings.
- Drop files onto the panel, or use Shelf → Add files. Drag files back out; open Actions for AirDrop, ZIP, conversion, or folder operations.
- Connect Calendar, Reminders, and Music/Spotify from Settings when wanted.
- Select a window in another app, open Window Snap, and choose a layout. Approve Accessibility access when macOS requests it.
- Choose a city once in Weather; it remembers the location and refreshes stale data when you return. GitHub and translation run from their controls.

## New in 0.3

Added editable and scheduled profiles, four customizable launcher apps, Reminders list/search/due-date controls, undo for window placement, configurable wellbeing goals, timer completion options, local backup export and an original app icon. Saved-state recovery now pauses writes if its recovery copy fails. The native capture gallery covers all modules and Settings.

## UI refinement from 0.2

The notch shell now has curved top shoulders, a translucent lower edge, a detached capsule dock, divider-based dashboard widgets, and compact module-specific sizes. Hover intent, spring expansion, staged content reveal, menu/editor protection, and cancellation of stale closing animations have been rebuilt.

Notes have trash/restore and real save status. Tasks retain failed submissions and support renaming; drafts and translation choices survive module switches. Media includes seeking and a smooth elapsed clock. Weather remembers the selected location and avoids relabeling old data with new units. File-operation busy state survives module changes, and image conversion runs off the main thread. See [change details](docs/CHANGES.md).

After the build succeeds, run this on your Mac:

```bash
bash scripts/capture-ui.sh
```

It saves 43 PNGs of the actual native views under `build-logs/ui/`: all 16 modules at two widths, six additional states and five Settings tabs. It writes a dimensions manifest and opens a local review gallery. It does not capture other apps or load your saved notes. These are static layout captures; test hovering on your physical notch separately using [the motion checklist](docs/UI-MOTION.md).

## What to read next

- [Research and reference observations](docs/RESEARCH.md)
- [Exact feature coverage and differences](docs/PARITY.md)
- [Mac verification checklist](docs/MAC-TEST.md)
- [Validation results](docs/VALIDATION.md)
- [Architecture](docs/ARCHITECTURE.md)
- [UI and motion specification](docs/UI-MOTION.md)

The development environment was Windows. Swift syntax and package structure have been checked; the native compiler, unit tests, rendering, permissions, and integrations still require your Mac. If compilation fails, send the generated build log. For placement or appearance issues, include a screenshot and the display scaling setting.
