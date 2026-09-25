# UI and motion verification

OpenNotch's layout is matched to other notch apps using a screen recording of other notch apps 1.9.9.6 on this Mac (measurements in [DESIGN-REFERENCE.md](DESIGN-REFERENCE.md)). No other notch apps images or code are used. Animation values are OpenNotch's own tuning, adjustable in Settings > Interaction.

## Sequence and settings

| Stage | Behavior | Setting |
|---|---|---|
| Approach | Trigger area extends 10 pt beyond the collapsed notch. Passing through faster than the hover delay does not open it. | Hover Delay: Instant 0 / Short 70 / Default 140 / Long 350 ms. Activation: Hover, or Hover + Click (the notch edge brightens on hover; click to open). |
| Open | The window grows first with its top edge fixed; only the SwiftUI surface animates. Collapsed content leaves within 60 ms so it never overlaps the header. | Open Animation: Default (0.38 s, 0.88 damping), Smooth (0.5, 1.0), Bouncy (0.42, 0.68), Snappy (0.26, 0.9). |
| Contents and dock | Content fades and drops 8 pt after 70 ms; the dock follows after 100 ms. | |
| Leave | Leaving the panel and dock for the grace period collapses it. The gap between panel and dock counts as inside. | Deactivation: Mouse Leave or Click Outside. Hide Speed: Fast 120 / Default 320 / Relaxed 700 ms grace, 160 / 240 / 340 ms collapse. |
| Close | The dock fades in 80 ms, the surface collapses, then the window shrinks back to the notch band and the dock leaves the layout. | |
| Hold | Pin, text editing, menus, popovers, sheets, a held mouse button, a pending AI approval, and file or window drags keep it open. Escape always closes. | |
| Reduced motion | No springs, fades, pressed scaling or looping animation (spectrum, pulses, spinners, symbol effects). | Settings > General > Reduce Animation, or the macOS setting. |

## Capture gallery

`bash scripts/build.sh`, then `bash scripts/capture-ui.sh` renders every module and state from in-memory sample data (no personal data) into `build-logs/ui/` and opens a review page: 17 modules, collapsed states (idle, music, timer, approval), empty and connect states, drop tiles, snap zones, month and list calendar views, peek cards (track, device, charging, agent finished, meeting), seven Settings pages and an accent-color check. These are real SwiftUI views but can't show camera placement or hover timing, so check those on the live notch.

To capture the live app without anything else on screen, capture only OpenNotch's window (`screencapture -o -l <window id>`); never full-screen captures.

## Physical notch checks

1. Approach slowly from below: the surface stays attached to the top edge and content appears once there's room.
2. Sweep quickly across the notch: it stays closed. Hover and hold: it opens.
3. Open, leave, and re-enter repeatedly: no late snap, no clipped dock.
4. Cross the gap to the dock and switch modules: it stays open; the width and height change stays centered on the camera.
5. Open the profile menu, a context menu, the info popover, a file picker and the Reminders due-date control: the panel never collapses underneath them.
6. Type in a task or note, move away: editing continues.
7. Escape with the pointer still on the notch: stays closed until you leave and return.
8. Try every Interaction option, including Click Outside and Hover + Click.
9. Drag a file onto the notch: tiles appear and each tile highlights; dropping outside a tile keeps the file on the Shelf.
10. Drag a window by its title bar to the top of the screen: snap zones appear; release over one to snap, or drag away to cancel.
11. Reduced motion in the app, then in macOS Accessibility.
12. Repeat at your display scaling, in fullscreen apps, across Spaces, after reconnecting an external display, and after sleep/wake.

For a timing problem, record the failed step, the display scale and a short screen recording; static images can't show motion.
