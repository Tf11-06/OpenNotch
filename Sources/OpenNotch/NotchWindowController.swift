import AppKit
import SwiftUI
import Combine
import NotchCore

enum PointerPolling: Comparable { case none, slow, fast }

@MainActor final class NotchPresentation: ObservableObject {
    @Published var open = false
    /// True once the window has shrunk to the notch band; the dock leaves the layout so nothing overflows
    /// the 32 pt window (NSHostingView centers oversized content, which pushed the collapsed row off screen).
    @Published var shrunk = true
    /// Pointer is over the collapsed notch (used for Hover + Click feedback).
    @Published var hovering = false
    /// The live activity in the collapsed notch (nil: nothing live, so it hides behind the camera housing).
    @Published var activity: CollapsedActivity?
    var idle: Bool { activity == nil }
    /// A peek card is showing below the camera band.
    @Published var peeking = false
    @Published var width: CGFloat = 1000
    @Published var contentHeight: CGFloat = 250
    let notchWidth: CGFloat
    let topInset: CGFloat
    let hasNotch: Bool
    /// EXPERIMENTAL touch layout (Settings ▸ Displays). Off by default; everything below behaves as before when false.
    let touchMode: Bool
    /// Sideways nudge from the screen's center (displays without a camera notch only).
    let offsetX: CGFloat
    init(screen: NSScreen, preferences: Preferences = Preferences()) {
        touchMode = preferences.touchMode ?? false
        let gap: Double? = (screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil)
            ? Double(screen.auxiliaryTopRightArea!.minX - screen.auxiliaryTopLeftArea!.maxX) : nil
        if case .physicalNotch(let width) = Cutout.detect(auxiliaryGap: gap) {
            notchWidth = CGFloat(width); hasNotch = true; offsetX = 0
        } else {
            notchWidth = NotchPlacement.pillWidth(preferences.pillWidth); hasNotch = false
            offsetX = NotchPlacement.offsetX(preferences.notchOffsetX, screenWidth: screen.frame.width)
        }
        topInset = max(32, screen.safeAreaInsets.top)
    }
    /// Reserved width of the collapsed window: room for the widest compact wing.
    var closedWidth: CGFloat { notchWidth + 2 * CollapsedActivity.maxWing }
    /// Collapsed and idle: nothing but the physical notch shows (on a screen without one, nothing at all).
    /// In touch mode a display without a camera notch keeps a visible handle to tap, since there is no hover to reveal it.
    var concealed: Bool { idle && !hovering && !open && !peeking && !(touchMode && !hasNotch) }
    /// Compact width follows what is showing, like a Dynamic Island.
    var restWidth: CGFloat { concealed || (touchMode && idle) ? notchWidth : notchWidth + 2 * CollapsedActivity.wing(for: activity) }
    var peekWidth: CGFloat { notchWidth + 2 * PeekLayout.wing }
    var peekHeight: CGFloat { PeekLayout.height }
    var collapsedWidth: CGFloat { peeking ? peekWidth : restWidth }
    var surfaceHeight: CGFloat { topInset + contentHeight }
    var envelopeHeight: CGFloat { surfaceHeight + NotchLayout.dockGap + NotchLayout.dockHeight + 8 }
}

/// Grow the transparent window BEFORE animating its SwiftUI surface. Keep the
/// envelope until the closing animation finishes; a generation cancels stale closes.
@MainActor final class NotchWindowController {
    let panel: NotchPanel
    let screen: NSScreen
    let presentation: NotchPresentation
    private let store: Store
    private var intent = HoverIntent()
    private var generation = 0
    private var settlingUntil: TimeInterval = 0
    /// An open or a peek has been requested and its spring starts on the next run-loop turn.
    private var pendingOpen = false
    private var pendingPeek = false
    /// Told when the open state has actually changed (including a deferred open), so the app can sync.
    var onOpenChanged: (() -> Void)?
    var expanded: Bool { presentation.open }
    /// Black band over the menu bar while open ("Hide menu bar while expanded"); created on first use.
    private var hiddenFromCapture: NSWindow.SharingType { store.state.preferences.hideFromCapture == true ? .none : .readOnly }
    private func applyCapturePrivacy() {
        panel.sharingType = hiddenFromCapture
        menuBarCover?.sharingType = hiddenFromCapture
    }
    private var menuBarCover: NSPanel?
    private func updateMenuBarCover(open: Bool) {
        let wanted = open && (store.state.preferences.hideMenuBar ?? false)
        guard wanted || menuBarCover?.isVisible == true else { return }
        let height = max(presentation.topInset, screen.frame.maxY - screen.visibleFrame.maxY)
        if menuBarCover == nil {
            let cover = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            cover.isOpaque = false; cover.backgroundColor = .black; cover.hasShadow = false; cover.ignoresMouseEvents = true
            cover.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
            cover.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            cover.isReleasedWhenClosed = false; cover.alphaValue = 0; cover.sharingType = hiddenFromCapture
            menuBarCover = cover
        }
        guard let cover = menuBarCover else { return }
        cover.setFrame(NSRect(x: screen.frame.minX, y: screen.frame.maxY - height, width: screen.frame.width, height: height), display: false)
        if wanted { cover.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = reduceMotion ? 0 : (wanted ? 0.18 : 0.14)
            cover.animator().alphaValue = wanted ? 1 : 0
        }, completionHandler: { [weak cover] in
            MainActor.assumeIsolated { if !wanted { cover?.orderOut(nil) } }
        })
    }
    init(screen: NSScreen, store: Store) {
        self.screen = screen; self.store = store
        presentation = NotchPresentation(screen: screen, preferences: store.state.preferences)
        panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false; panel.isMovable = false
        let hosting = NSHostingView(rootView: NotchView(store: store, presentation: presentation))
        hosting.sizingOptions = []
        panel.contentView = hosting
        refreshLayout()
        panel.setFrame(closedFrame, display: true)
    }
    /// Horizontal center of the notch: the screen's center, nudged on displays without a camera notch.
    var centerX: CGFloat { screen.frame.midX + presentation.offsetX }
    var closedFrame: NSRect {
        NSRect(x: centerX - presentation.closedWidth / 2,
               y: screen.frame.maxY - presentation.topInset,
               width: presentation.closedWidth, height: presentation.topInset)
    }
    /// The collapsed window while a peek shows: the card's size, centered under the camera.
    private var peekFrame: NSRect {
        NSRect(x: centerX - presentation.peekWidth / 2, y: screen.frame.maxY - presentation.topInset - presentation.peekHeight,
               width: presentation.peekWidth, height: presentation.topInset + presentation.peekHeight)
    }
    private var notchFrame: NSRect {
        NSRect(x: centerX - presentation.notchWidth / 2, y: screen.frame.maxY - presentation.topInset,
               width: presentation.notchWidth, height: presentation.topInset)
    }
    var pointerInside: Bool { expanded && expandedFrame.insetBy(dx: -8, dy: -8).contains(NSEvent.mouseLocation) }
    private var expandedFrame: NSRect {
        NSRect(x: centerX - presentation.width / 2,
               y: screen.frame.maxY - presentation.envelopeHeight,
               width: presentation.width, height: presentation.envelopeHeight)
    }
    private var reduceMotion: Bool {
        store.state.preferences.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    private var settleDuration: Double { max((store.state.preferences.openAnimation ?? .standard).settle, (store.state.preferences.hideSpeed ?? .standard).closeDuration + 0.1) }
    private var restingFrame: NSRect { expanded ? expandedFrame : (presentation.peeking ? peekFrame : closedFrame) }
    func show() { panel.setFrame(restingFrame, display: true); panel.orderFrontRegardless() }
    /// Swell into (or out of) a peek card. Like opening, the window grows first and the spring starts a
    /// run-loop turn later; on the way out the window shrinks once the spring has settled.
    func updatePeek() {
        // Opening wins: finishOpening clears the peek, and touching the frame here would cancel the open.
        guard !pendingOpen else { return }
        let wanted = store.peek != nil && !expanded
        guard wanted != (presentation.peeking || pendingPeek) else { return }
        generation += 1
        if wanted {
            presentation.shrunk = true
            panel.setFrame(peekFrame, display: true)
            pendingPeek = true
            let current = generation
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == current, !self.expanded else { return }
                self.pendingPeek = false
                self.presentation.peeking = true
            }
        } else {
            pendingPeek = false
            presentation.peeking = false
            settlingUntil = ProcessInfo.processInfo.systemUptime + (reduceMotion ? 0 : 0.5)
            settleEnvelope()
        }
    }
    func hide() { generation += 1; pendingOpen = false; pendingPeek = false; presentation.open = false; updateMenuBarCover(open: false); panel.orderOut(nil) }
    func refreshLayout() {
        applyCapturePrivacy()
        let width = min(screen.frame.width - 40, NotchLayout.width(module: store.selected, preferred: store.state.preferences.width))
        let height = CGFloat(NotchLayout.contentHeight(module: store.selected, roomy: store.roomy || store.mirrorOn,
                                                      shelfEmpty: store.state.shelf.isEmpty, dashboardRows: store.state.preferences.dashboardRows,
                                                      mediaCompact: store.mediaCompact)) + NotchLayout.belowNotch
        // Reserve whichever rectangle is larger while the visual surface interpolates.
        if expanded {
            reserve(width: max(width, presentation.width), height: max(height, presentation.contentHeight))
        }
        presentation.width = width; presentation.contentHeight = height
        if expanded { settleEnvelope() }
    }
    private func reserve(width: CGFloat, height: CGFloat) {
        let totalHeight = presentation.topInset + height + NotchLayout.dockGap + NotchLayout.dockHeight + 8
        panel.setFrame(NSRect(x: centerX - width / 2, y: screen.frame.maxY - totalHeight,
                              width: width, height: totalHeight), display: true)
    }
    func setOpen(_ open: Bool, explicit: Bool = false, keyboardFocus: Bool = false) {
        if explicit && !open { intent.suppressUntilExit() }
        if explicit && open && !expandedFrame.insetBy(dx: -8, dy: -8).contains(NSEvent.mouseLocation) { intent.openedWithoutPointer() }
        // A close during a pending (deferred) open must cancel it, so compare with the requested state.
        guard open != (presentation.open || pendingOpen) else {
            if keyboardFocus { panel.makeKey() }
            return
        }
        generation += 1
        pendingOpen = false; pendingPeek = false
        if open {
            let widened = panel.frame != expandedFrame
            presentation.shrunk = false
            store.snap.rememberFrontmostApp()
            panel.setFrame(expandedFrame, display: true)
            panel.orderFrontRegardless()
            if widened && !reduceMotion {
                // Start the spring one run-loop turn later, once SwiftUI has laid out at the new window size.
                // Otherwise the resize joins the animated transaction and the surface grows from the old
                // center (off to the left) before sliding into place.
                pendingOpen = true
                let current = generation
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == current else { return }
                    self.pendingOpen = false
                    self.finishOpening(true, keyboardFocus: keyboardFocus)
                }
                return
            }
        }
        finishOpening(open, keyboardFocus: keyboardFocus)
    }
    private func finishOpening(_ open: Bool, keyboardFocus: Bool) {
        // Host has the final available area; only the clipped surface animates.
        if open { presentation.peeking = false; store.clearPeek() }
        presentation.open = open
        updateMenuBarCover(open: open)
        settlingUntil = ProcessInfo.processInfo.systemUptime + (reduceMotion ? 0 : settleDuration)
        if !open { panel.resignKey() }
        if keyboardFocus { panel.makeKey() }
        settleEnvelope()
        onOpenChanged?()
    }
    private func settleEnvelope() {
        generation += 1
        let current = generation
        let delay = reduceMotion ? 0 : settleDuration
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == current else { return }
            if !self.expanded { self.presentation.shrunk = true }
            self.panel.setFrame(self.restingFrame, display: true)
        }
    }
    /// How often the pointer must be sampled when it isn't moving (mouse-move events cover the rest).
    /// Fast only while a delay is counting down or the surface is settling; slow while the pointer is
    /// away from an open notch, so a hold that ends (menu closed, pin off, approval answered) still closes it.
    /// Resting inside the open notch, or anywhere while collapsed, needs no timer at all.
    func pollingRate(at point: NSPoint) -> PointerPolling {
        if pendingOpen || pendingPeek || intent.timing || ProcessInfo.processInfo.systemUptime < settlingUntil { return .fast }
        if expanded && !expandedFrame.insetBy(dx: -8, dy: -8).contains(point) { return .slow }
        return .none
    }
    /// Whether the pointer is near enough that its moves must be evaluated (not skipped by the far fast path).
    private func isNear(_ point: NSPoint) -> Bool {
        expanded || closedFrame.insetBy(dx: -140, dy: -120).contains(point)
    }
    private var lastPointerWasFar = false
    /// Fast path for the global mouse monitor: once the pointer is far from a collapsed notch, later moves
    /// return immediately (the first far move still runs so hover state resets and clicks pass through).
    func pointerDecisionIfNeeded(at point: NSPoint, menuTracking: Bool) -> Bool? {
        let far = !isNear(point)
        if far && lastPointerWasFar { return nil }
        lastPointerWasFar = far
        return pointerDecision(at: point, menuTracking: menuTracking)
    }
    func pointerDecision(at point: NSPoint, menuTracking: Bool) -> Bool? {
        // Mid-open, hover intent would see "collapsed" and forget an explicit (keyboard) open.
        if pendingOpen { return nil }
        let now = ProcessInfo.processInfo.systemUptime
        // A small area BELOW the camera catches an upward approach before the pointer
        // reaches the physical cutout, including pixels outside the collapsed window.
        // While concealed only the camera housing reacts; once the wings show, all of them count.
        let visibleClosed = presentation.peeking ? peekFrame : (presentation.idle && !presentation.hovering ? notchFrame : closedFrame)
        let trigger = visibleClosed.insetBy(dx: -10, dy: -10)
        let openRegion = expandedFrame.insetBy(dx: -8, dy: -8)
        let editing = panel.isKeyWindow && (panel.firstResponder as? NSTextView)?.isEditable == true
        let childVisible = panel.childWindows?.contains(where: { $0.isVisible }) == true
        let hold = store.pinned || menuTracking || NSApp.modalWindow != nil || panel.attachedSheet != nil || childVisible || editing || NSEvent.pressedMouseButtons != 0 || now < settlingUntil
            || (store.selected == .agents && store.agents.needsAttention)
        let shell = NSRect(x: expandedFrame.minX, y: screen.frame.maxY - presentation.surfaceHeight,
                           width: expandedFrame.width, height: presentation.surfaceHeight)
        let dockWidth = min(presentation.width - 20, CGFloat(store.state.preferences.dock.count) * CGFloat(TouchLayout.dockStep(touch: presentation.touchMode)) + 16)
        let dock = NSRect(x: centerX - dockWidth / 2, y: expandedFrame.minY + 8,
                          width: dockWidth, height: NotchLayout.dockHeight)
        // Empty space beside the detached dock must not block other apps.
        let ignore = expanded ? !(shell.contains(point) || dock.contains(point)) : !visibleClosed.contains(point)
        // Touch never moves the pointer, so the pointer-based decision can be stale when a finger lands: keep the collapsed handle tappable.
        let ignoreEvents = presentation.touchMode && !expanded ? false : ignore
        if panel.ignoresMouseEvents != ignoreEvents { panel.ignoresMouseEvents = ignoreEvents }
        let hovering = !expanded && trigger.contains(point)
        if presentation.hovering != hovering { presentation.hovering = hovering }
        return intent.update(time: now, inTrigger: trigger.contains(point), inExpandedRegion: openRegion.contains(point),
                             expanded: expanded, automaticOpening: store.state.preferences.expandOnHover && !store.snoozed,
                             holdOpen: hold, openDelay: HoverDelay.resolved(custom: store.state.preferences.hoverDelaySeconds, preset: store.state.preferences.hoverDelay),
                             closeDelay: (store.state.preferences.hideSpeed ?? .standard).closeDelay,
                             closeOnLeave: (store.state.preferences.deactivation ?? .mouseLeave) == .mouseLeave && !presentation.touchMode)
    }
}
