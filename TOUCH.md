# OpenNotch Touch

> **Experimental. Untested on touch hardware.** Nobody has run this on a touchscreen Mac. It may be broken. For everyday use, get [`main`](https://github.com/Tf11-06/OpenNotch/tree/main).

This branch (`OpenNotch-Touch`) adds an opt-in Touch Layout for touchscreen MacBook Pros.

## What it does

With the setting on:

- A display without a camera notch keeps a visible handle to tap instead of hiding until hover.
- The collapsed panel stays clickable without relying on where the pointer was last.
- Circle buttons get a 36 pt hit area and the dock icons a 44 pt pitch.
- A Close button appears in the header, and close-on-mouse-leave is off.
- Only the header row switches modules by swiping, so one-finger scrolling scrolls content.

With the setting off, which is the default, the app is meant to behave like `main`.

## Install and turn it on

You need macOS 14 or later and Xcode 26 or later. Quit OpenNotch first.

```bash
git clone -b OpenNotch-Touch https://github.com/Tf11-06/OpenNotch.git OpenNotch-Touch
cd OpenNotch-Touch
bash scripts/build.sh
```

Open `dist/OpenNotch.app`, then turn on **Settings > Displays > Touchscreen (Experimental) > Touch Layout**.

It has the same app identity and data folder (`~/Library/Application Support/OpenNotch/`) as the `main` build, so it replaces that build in Applications and shares your notes, tasks and settings. Back up that folder first. Update checks only know about releases from `main`, so installing one removes Touch Layout.

## Known gaps

None of these has been tried on touch hardware.

- Apple has not published the Dynamic Island's size, or what macOS reports for it, so only a camera notch is detected. See [the research notes](docs/touch-island-research.md).
- The handle may sit on top of the Island.
- Tap-outside to close may not work if touches skip global event monitors.
- Found by reading the code, not reproduced: while collapsed, the window accepts clicks across its whole width, including the transparent sides, so it may block menu bar items next to the notch.
- The new Settings text is English only.

## Report results

Open a [bug report](https://github.com/Tf11-06/OpenNotch/issues/new?template=bug_report.yml) and start the title with `Touch:`. Reports that things work are useful too. Include:

- The Mac model and macOS version.
- The commit you built (`git rev-parse --short HEAD`).
- The output of **Settings > Displays > Screen Report > Copy Report**. It lists your display names and sizes, and issues are public.
- What you tapped or swiped, what you expected and what happened.

## Keep it in sync with main

This is a long-lived branch. Merge `main` into it, do not rebase it, so testers can keep using `git pull`.

```bash
git fetch origin
git switch OpenNotch-Touch
git merge origin/main
swift build && swift test
git push origin OpenNotch-Touch
```

Update [CHANGES-TOUCH.md](CHANGES-TOUCH.md) whenever the difference from `main` changes. Do not merge this branch into `main` until it has been tested on hardware.
