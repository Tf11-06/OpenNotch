# Differences from main

Branch `OpenNotch-Touch`, started from `main` at 405ad5d. **Experimental and untested on touch hardware.**

## App

- New `touchMode` preference, off by default: **Settings > Displays > Touchscreen (Experimental)**.
- Visible handle on displays without a camera notch, 36 pt button hit areas, 44 pt dock pitch, a Close button, no close-on-mouse-leave, and module swiping on the header row only.
- **Copy Report** button that copies what each display reports.
- Notch detection moved into `Cutout.detect` in `NotchCore`, with the same result as the check on `main`.

## Code and repository

- Added: `Sources/NotchCore/TouchLayout.swift`, `Tests/NotchCoreTests/TouchLayoutTests.swift`, `docs/touch-island-research.md`, `TOUCH.md`, `CHANGES-TOUCH.md`.
- Edited: `App.swift`, `NotchScreens.swift`, `NotchView.swift`, `NotchWindowController.swift`, `SettingsView.swift`, `Models.swift`, `README.md`, `docs/CHANGES.md`.
- CI also runs on pushes to this branch.
