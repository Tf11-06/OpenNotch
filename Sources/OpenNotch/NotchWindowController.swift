import AppKit
import SwiftUI
import Combine
import NotchCore

@MainActor final class NotchPresentation: ObservableObject {
    @Published var open = false
    @Published var width: CGFloat = 940
    @Published var contentHeight: CGFloat = 250
    let notchWidth: CGFloat
    let topInset: CGFloat
    init(screen: NSScreen) {
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notchWidth = max(140, right.minX - left.maxX)
        } else { notchWidth = 180 }
        topInset = max(32, screen.safeAreaInsets.top)
    }
    var closedWidth: CGFloat { notchWidth + 156 }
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
    var expanded: Bool { presentation.open }
    init(screen: NSScreen, store: Store) {
        self.screen = screen; self.store = store
        presentation = NotchPresentation(screen: screen)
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
    var closedFrame: NSRect {
        NSRect(x: screen.frame.midX - presentation.closedWidth / 2,
               y: screen.frame.maxY - presentation.topInset,
               width: presentation.closedWidth, height: presentation.topInset)
    }
    private var expandedFrame: NSRect {
        NSRect(x: screen.frame.midX - presentation.width / 2,
               y: screen.frame.maxY - presentation.envelopeHeight,
               width: presentation.width, height: presentation.envelopeHeight)
    }
    private var reduceMotion: Bool {
        store.state.preferences.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    func show() { panel.setFrame(expanded ? expandedFrame : closedFrame, display: true); panel.orderFrontRegardless() }
    func hide() { generation += 1; presentation.open = false; panel.orderOut(nil) }
    func refreshLayout() {
        let width = min(screen.frame.width - 40, NotchLayout.width(module: store.selected, preferred: store.state.preferences.width))
        let height = CGFloat(NotchLayout.contentHeight(module: store.selected, roomy: store.roomy,
                                                      shelfEmpty: store.state.shelf.isEmpty))
        // Reserve whichever rectangle is larger while the visual surface interpolates.
        if expanded {
            reserve(width: max(width, presentation.width), height: max(height, presentation.contentHeight))
        }
        presentation.width = width; presentation.contentHeight = height
        if expanded { settleEnvelope() }
    }
    private func reserve(width: CGFloat, height: CGFloat) {
        let totalHeight = presentation.topInset + height + NotchLayout.dockGap + NotchLayout.dockHeight + 8
        panel.setFrame(NSRect(x: screen.frame.midX - width / 2, y: screen.frame.maxY - totalHeight,
                              width: width, height: totalHeight), display: true)
    }
    func setOpen(_ open: Bool, explicit: Bool = false, keyboardFocus: Bool = false) {
        if explicit && !open { intent.suppressUntilExit() }
        guard open != presentation.open else {
            if keyboardFocus { panel.makeKey() }
            return
        }
        generation += 1
        if open {
            store.snap.rememberFrontmostApp()
            panel.setFrame(expandedFrame, display: true)
            panel.orderFrontRegardless()
        }
        // Host has the final available area; only the clipped surface animates.
        presentation.open = open
        settlingUntil = ProcessInfo.processInfo.systemUptime + (reduceMotion ? 0 : NotchLayout.settleDuration)
        if !open { panel.resignKey() }
        if keyboardFocus { panel.makeKey() }
        settleEnvelope()
    }
    private func settleEnvelope() {
        generation += 1
        let current = generation
        let delay = reduceMotion ? 0 : NotchLayout.settleDuration
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.generation == current else { return }
            self.panel.setFrame(self.expanded ? self.expandedFrame : self.closedFrame, display: true)
        }
    }
    func pointerDecision(at point: NSPoint, menuTracking: Bool) -> Bool? {
        let now = ProcessInfo.processInfo.systemUptime
        // A small area BELOW the camera catches an upward approach before the pointer
        // reaches the physical cutout, including pixels outside the collapsed window.
        let trigger = closedFrame.insetBy(dx: -10, dy: -10)
        let openRegion = expandedFrame.insetBy(dx: -8, dy: -8)
        let editing = panel.isKeyWindow && (panel.firstResponder as? NSTextView)?.isEditable == true
        let childVisible = panel.childWindows?.contains(where: { $0.isVisible }) == true
        let hold = store.pinned || menuTracking || NSApp.modalWindow != nil || panel.attachedSheet != nil || childVisible || editing || NSEvent.pressedMouseButtons != 0 || now < settlingUntil
        let shell = NSRect(x: expandedFrame.minX, y: screen.frame.maxY - presentation.surfaceHeight,
                           width: expandedFrame.width, height: presentation.surfaceHeight)
        let dockWidth = min(presentation.width - 20, CGFloat(store.enabled.count) * 35 + 20)
        let dock = NSRect(x: screen.frame.midX - dockWidth / 2, y: expandedFrame.minY + 8,
                          width: dockWidth, height: NotchLayout.dockHeight)
        // Empty space beside the detached dock must not block other apps.
        panel.ignoresMouseEvents = expanded ? !(shell.contains(point) || dock.contains(point)) : !closedFrame.contains(point)
        return intent.update(time: now, inTrigger: trigger.contains(point), inExpandedRegion: openRegion.contains(point),
                             expanded: expanded, automaticOpening: store.state.preferences.expandOnHover,
                             holdOpen: hold)
    }
}
