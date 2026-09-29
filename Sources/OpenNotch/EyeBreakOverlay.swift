import SwiftUI
import AppKit
import NotchCore

/// The 20-20-20 reminder: a soft, blurred sheet over the screen with a countdown ("look at something far away").
/// It never takes focus, Esc or Skip closes it, and finishing it counts as a movement break.
@MainActor final class EyeBreakOverlay {
    private var panels: [NSPanel] = []
    private var timer: Timer?
    private let model = EyeBreakModel()
    var isShowing: Bool { !panels.isEmpty }
    /// Called with true when the countdown finished (not skipped).
    var onFinish: ((Bool) -> Void)?

    func show(seconds: Int, reduceMotion: Bool, hiddenFromCapture: Bool = false) {
        guard !isShowing else { return }
        model.total = max(5, seconds); model.remaining = model.total
        for screen in NSScreen.screens {
            let panel = EyeBreakPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
            panel.level = .screenSaver
            panel.sharingType = hiddenFromCapture ? .none : .readOnly
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.isReleasedWhenClosed = false
            panel.onEscape = { [weak self] in self?.finish(completed: false) }
            let host = NSHostingView(rootView: EyeBreakView(model: model, reduceMotion: reduceMotion) { [weak self] in self?.finish(completed: false) })
            host.frame = NSRect(origin: .zero, size: screen.frame.size)
            panel.contentView = host
            panel.setFrame(screen.frame, display: true)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            panel.makeKey()
            NSAnimationContext.runAnimationGroup { $0.duration = reduceMotion ? 0 : 0.4; panel.animator().alphaValue = 1 }
            panels.append(panel)
        }
        NSSound(named: NSSound.Name("Pop"))?.play()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.model.remaining -= 1
                if self.model.remaining <= 0 { self.finish(completed: true) }
            }
        }
    }
    func finish(completed: Bool) {
        timer?.invalidate(); timer = nil
        let closing = panels; panels = []
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; closing.forEach { $0.animator().alphaValue = 0 } },
                                             completionHandler: { closing.forEach { $0.orderOut(nil) } })
        onFinish?(completed)
    }
}

@MainActor final class EyeBreakModel: ObservableObject {
    @Published var remaining = 20
    var total = 20
}
private final class EyeBreakPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

struct EyeBreakView: View {
    @ObservedObject var model: EyeBreakModel
    let reduceMotion: Bool
    let skip: () -> Void
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).overlay(Color.black.opacity(0.35)).overlay(RadialGradient(colors: [Theme.accent.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 520)).ignoresSafeArea()
            VStack(spacing: 22) {
                ZStack {
                    Circle().stroke(.white.opacity(0.12), lineWidth: 6)
                    Circle().trim(from: 0, to: CGFloat(model.remaining) / CGFloat(max(1, model.total)))
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                        .animation(reduceMotion ? nil : .linear(duration: 1), value: model.remaining)
                    Text("\(max(0, model.remaining))").font(.system(size: 44, weight: .light)).monospacedDigit().contentTransition(.numericText(countsDown: true)).animation(reduceMotion ? nil : .smooth, value: model.remaining)
                }.frame(width: 116, height: 116)
                VStack(spacing: 6) {
                    Text("Rest your eyes").font(.system(size: 26, weight: .semibold))
                    Text("Look at something about 20 feet away.").font(.system(size: 15)).foregroundStyle(.secondary)
                }
                Button(action: skip) { Text(loc("Skip")).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 22).padding(.vertical, 8).background(.white.opacity(0.14), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5)) }.buttonStyle(.pressable).keyboardShortcut(.cancelAction)
            }.foregroundStyle(.white)
        }
    }
}
