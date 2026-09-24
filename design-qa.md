# Native design QA

final result: blocked

Public source evidence: dashboard, media and shelf layouts were observed in the other notch apps browser gallery; full-resolution dashboard, Notes and Shelf images were re-inspected for 0.2. The reference showed a flush-top black panel with rounded lower corners, a lighter lower edge and a detached compact module dock.

Implementation target: original SwiftUI/AppKit UI adopting those structures and macOS controls. Version 0.2 adds a curved silhouette, separated panel-envelope and surface animations, staged reveal, compact module dimensions, and draft-preserving behavior. Version 0.3 adds configurable feature workflows, an original app icon and a native capture gallery covering all modules and Settings. The native capture script will render 43 fixture screenshots on a Mac; those captures have not been run here.

Blocking condition: this host is Windows. It has no macOS SDK, WindowServer or physical MacBook notch. No native screenshot, same-viewport side-by-side comparison, or runtime interaction test can be produced here. Exact visual matching is unverified.

This file accompanies a **native source handoff for testing**, not a passed Product Design web prototype. The frontend URL-to-code workflow does not apply to the native product build. Do not report the app as visually verified until MAC-TEST.md and a same-scale comparison pass on a Mac.
