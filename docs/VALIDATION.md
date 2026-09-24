# Validation record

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
