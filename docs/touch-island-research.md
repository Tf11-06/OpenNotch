# Touchscreen MacBook Pro and Dynamic Island: research notes

Status: **experimental and untested on touch hardware.** Nobody on the project has access to one of these Macs.

## What is confirmed

- Apple announced the MacBook Pro with PROLED XDR Display on Oct 28, 2026 (14.2 and 16.3 inch, touch built into the panel).
- Apple says macOS "automatically translates touches into clicks" and that a smaller Dynamic Island replaces the notch (Spotlight, Live Activities, Siri AI).
- Apple's announcement gives no Island dimensions and says nothing about third-party apps using that area.

## Reported by third-party write-ups of Apple's developer material (not verified against Apple's pages)

- Direct touches do not go through the responder chain or event monitors, and there is no hover (no mouseMoved) for touch.
- macOS touch target is 36 pt.
- A swipe at the top edge reveals the menu bar, and a swipe over the Island invokes Siri.

## Not known

- Island size, position and shape.
- What `safeAreaInsets`, `auxiliaryTopLeftArea` and `auxiliaryTopRightArea` return on these Macs.
- Whether touch taps reach global `NSEvent` monitors.

## What the experimental Touch Layout changes

Only when Settings > Displays > Touch Layout is on (`Preferences.touchMode`):

- A display without a camera notch keeps a visible handle instead of hiding until hover.
- The panel stays tappable while collapsed instead of relying on the last mouse position.
- Circle buttons get a 36 pt hit area and the dock icons a 44 pt pitch.
- A Close button appears in the header, and closing on mouse leave is off.
- Only the header row switches modules by swiping, so one-finger scrolling scrolls content.

Open issues: the handle may sit on top of the Island, and tap-outside to close may not work if touches skip global monitors.

`NotchScreens.report()` (Settings > Displays > Copy Report) prints the screen values needed to settle the unknowns above.
