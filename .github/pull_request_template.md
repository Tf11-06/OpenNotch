## What changed

<!-- One or two sentences on what this PR does and why. -->

## How it was tested

- [ ] `swift build` passes on my Mac
- [ ] `swift test` passes on my Mac
- [ ] Checked the change by hand in the running app (`bash scripts/build.sh`)
- [ ] Ran the Mac test checklist (`docs/development/MAC-TEST.md`) (larger UI changes)

## Checklist

- [ ] New logic lives in `NotchCore` with a unit test
- [ ] New settings are optional fields, so older saves still load
- [ ] New user-facing strings are in all localizations (see `docs/LOCALIZING.md`)
- [ ] Added a line to `docs/CHANGES.md` if a user would notice
- [ ] Idle CPU and memory are unchanged (`bash scripts/benchmark-idle.sh OpenNotch 60`) if this touches the collapsed notch

## Screenshots

<!-- For UI changes. Use `bash scripts/capture-ui.sh` or a capture of OpenNotch's own window, never a full-screen capture. -->
