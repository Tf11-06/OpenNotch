# Validation record

## First Mac validation — September 24, 2026

Hardware: MacBook Pro, built-in Liquid Retina XDR, 1512×982 pt at 2×, notch 185×32 pt. macOS 26.6.2, Xcode toolchain Swift 6.4.

| Check | Result |
|---|---|
| Native compile | **Pass** after two fixes in UtilityViews.swift (`NSBitmapImageRep(contentsOf:)` does not exist; ambiguous `.init()` for `NSWorkspace.OpenConfiguration`). |
| XCTest | **Pass**: 52/52 (September 25, 2026: agents and hooks, interaction, dynamic notch, state policy, review regressions). |
| Packaging, icon, ad-hoc signature | **Pass** via `scripts/build.sh`. |
| Capture gallery | **Pass** for expanded states (46 images). Collapsed-state captures (`state-quiet/music/timer/approval`) render an empty black bar; the live collapsed notch renders correctly, so this is a gallery sizing bug. |
| Live notch: hover open, settle, detached dock | **Pass** by pointer-driven test and screen capture. |
| Now Playing (vendored mediaremote-adapter) | **Pass**: reads browser media (Firefox/YouTube) and Music; helper exits on quit, SIGTERM and parent death. |
| Agentic Coding hook round trip | **Pass**: `OpenNotch --agent-hook` → socket → auto-revealed approval card → Allow → Claude Code `permissionDecision: allow` JSON. |
| Hold-open while approval pending | **Pass** after fix (panel previously collapsed as the pointer was elsewhere). |

### Idle efficiency (60 s, panel closed, pointer away; `scripts/benchmark-idle.sh`)

| App | CPU | Wake-ups/s | Memory footprint |
|---|---|---|---|
| OpenNotch (after efficiency pass) | 0.15% | ~0 | 23 MB |

While expanded, OpenNotch uses ~3.5% CPU for live content. Hover-to-fully-open measured under 350 ms.

Not yet exercised on this Mac: EventKit/Reminders permission flows, Spotify/Music AppleScript mode, Window Snap Accessibility, Bluetooth, drag-and-drop Shelf, multi-display, Spaces/fullscreen, sleep/wake, reduced motion. Follow MAC-TEST.md and UI-MOTION.md for those.
