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
| AI Coding hook round trip | **Pass**: `OpenNotch --agent-hook` → socket → auto-revealed approval card → Allow → Claude Code `permissionDecision: allow` JSON. |
| Hold-open while approval pending | **Pass** after fix (panel previously collapsed as the pointer was elsewhere). |

### Idle efficiency (60 s, panel closed, pointer away; `scripts/benchmark-idle.sh`)

| App | CPU | Wake-ups/s | Memory footprint |
|---|---|---|---|
| other notch apps 1.9.9.6 | 4.02% | 5.1 | 231 MB |
| OpenNotch (after efficiency pass) | 0.15% | ~0 | 23 MB |

While expanded, OpenNotch uses ~3.5% CPU for live content. Hover-to-fully-open measured under 350 ms.

Not yet exercised on this Mac: EventKit/Reminders permission flows, Spotify/Music AppleScript mode, Window Snap Accessibility, Bluetooth, drag-and-drop Shelf, multi-display, Spaces/fullscreen, sleep/wake, reduced motion. Follow MAC-TEST.md and UI-MOTION.md for those.

## Original Windows record

Validation date: September 12–14, 2026. Current source: 0.3.0.

## Completed in Windows

- Parsed all 21 Swift files (including the icon-generation script) using the Tree-sitter Swift grammar; zero syntax findings after fixes.
- Reviewed file operations for argument-based subprocess invocation, duplicate destinations, moved bookmarks, preservation of source images, and atomic ZIP publication.
- Re-inspected full-resolution public dashboard, Notes and Shelf reference images. Updated structural layout and animation design; did not execute the licensed app.
- Reviewed window envelope/SwiftUI surface separation, camera-centered header, delayed-close invalidation and click-through dock margins.
- Reviewed draft ownership, failed Reminders submissions, stale media/weather responses, file-operation busy state and main-thread image work.
- Reviewed timer behavior for sleep, pause, phase transitions, preference edits and skip semantics.
- Reviewed profile and launcher editing, Reminder list ownership/read-only guards, due-date creation, original-window undo, generated icon setup and backup/recovery behavior.
- Validated both property-list files and the required bundle/permission keys.
- Inspected the source archive for a single project root, required files, script line endings and executable permissions.

## Authored but not executed

Twenty-two XCTest cases cover saved-state normalization, disabled-default recovery, daily schedule rollover/tie handling, legacy preference defaults, invalid numeric preferences, and hover intent, dock crossing, menu/editor holds, Escape suppression, disabling hover, playback clamping/pausing, backward-compatible optional state fields, and persisted pause/resume, overdue completion exactly once, long-break scheduling, DST day progress, running-duration stability, skip counting, and saved state/bookmark round-trip.

## Blocked by environment

- Swift compiler type checking and linking against Apple's SDKs.
- XCTest execution.
- App launch, signing verification, EventKit/Automation/Accessibility permission behavior.
- Icon generation, the 43-image native gallery, and all screenshot inspection.
- Notch geometry, animation, text layout, multi-display behavior and all native integration flows.
- Same-scale visual comparison against the original macOS app.

A grammar parser is not a Swift compiler. This source handoff is a preview for Mac validation, not a tested release. The build script, native capture script, UI-MOTION.md and MAC-TEST.md define the remaining gate. No generated native screenshots are bundled; they must be produced on the Mac.
