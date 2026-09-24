# UI and motion verification

The source targets the public [dashboard]((link removed)), [Notes]((link removed)), and [Shelf]((link removed)) structures. It does not embed those product images. Animation constants are our tuning choices: the original binary was not available to measure.

## Intended sequence

| Stage | Current behavior |
|---|---|
| Approach | The trigger extends 10 pt beyond the collapsed camera wings. A pointer crossing faster than 140 ms does not open the panel. |
| Open | The transparent window grows immediately with its top edge fixed to the screen. Only the SwiftUI surface visibly expands. |
| Shape | Opening uses a spring response of 0.38 s and damping fraction 0.88. These are SwiftUI spring parameters, not a guaranteed total duration. |
| Contents | Controls fade and move down 8 pt over 180 ms, beginning 70 ms after opening starts. |
| Dock | The detached dock fades and moves down 16 pt over 180 ms, beginning 100 ms after opening starts. |
| Leave | An uninterrupted 320 ms outside the expanded region requests collapse. The bridge between panel and dock counts as inside. |
| Close | The visible surface eases closed over 240 ms; the window envelope shrinks after 480 ms. Re-entry cancels stale envelope changes. |
| Hold | Pinning, text editing, menus, modal sheets, visible child windows and a held mouse button prevent hover collapse. Clicking another app dismisses an unpinned panel; Escape always dismisses. |
| Reduced motion | Geometry updates without spring, fade, movement or pressed-scale animation. |

## Capture the actual native layouts

Run `bash scripts/build.sh`, then `bash scripts/capture-ui.sh` on your logged-in Mac desktop. The capture command launches a short-lived instance using in-memory fixture data. It renders all 16 modules at 760 and 940 pt, six additional states (quiet/music/timer collapsed, a notice, roomy Notes, loaded Shelf), and five Settings tabs into `build-logs/ui/`: 43 images. A local HTML gallery opens for review. The manifest records both point and pixel dimensions.

No screenshots are bundled because the capture script has not been run on a Mac. Captures use real SwiftUI views, but a centered test window cannot verify camera placement, Spaces behavior, hover timing or blur against your wallpaper. Those require the running notch app.

Inspect every PNG at full size. Check header clearance, the four dashboard columns, complete button labels, note editor height, task input/list area, Shelf dashed outline, and separation between panel and dock. Check the live app with a notice banner visible, long event/task titles and a loaded Shelf. Use the roomy toggle where more vertical space is useful.

## Physical notch scenarios

1. Move upward slowly from the document area toward the notch. The black surface should remain attached to the top edge as it opens; contents should appear after there is space for them.
2. Sweep rapidly across the trigger. It should stay closed. Then hold over it and confirm it opens.
3. Open, leave, and immediately re-enter repeatedly. There should be no late snap to the collapsed window or clipped dock.
4. Move downward across the gap to the dock, then select Notes, Shelf and Dashboard. Crossing the gap must not collapse the app. Module size changes should keep the camera gap centered.
5. Open a profile menu, context menu, Shelf action menu, file picker, save dialog and Reminders due-date control. None should vanish because the pointer left the surface.
6. Type in a task field or Notes editor and move the pointer away. Editing should continue. Click another app to dismiss, then reopen and confirm the draft remains.
7. Press Escape while the pointer remains over the trigger. The panel must stay closed until you leave and return.
8. Click the pin, leave, unpin and leave again. Repeat with hover opening disabled and the global keyboard shortcut.
9. Enable reduced motion in the app, then separately in macOS Accessibility. Repeat opening, closing, module selection and button presses.
10. Repeat at your usual display scaling, at 760/940/1080 pt dashboard widths, in fullscreen, across Spaces, and after external-display reconnect and sleep/wake.

Record the failed scenario, display scale and a short screen recording if animation needs adjustment. Static images alone cannot verify the timing or pointer behavior.
