import SwiftUI
import AppKit
import NotchCore

/// A pill that shows an action's shortcut; click it, then press the new keys.
struct ShortcutRecorder: View {
    let action: ShortcutAction
    @ObservedObject var store: Store
    @State private var recording = false
    @State private var monitor: Any?
    @State private var message: String?

    private var current: Shortcut? { ShortcutMap.resolve(store.state.preferences.shortcuts)[action] }
    var body: some View {
        HStack(spacing: 8) {
            if let message {
                Text(message).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(1)
            } else if store.shortcutIssues.contains(action) {
                Text("In use by another app").font(.system(size: 11)).foregroundStyle(.orange).lineLimit(1)
            }
            Button(action: toggle) {
                Text(recording ? loc("Press keys…") : current?.display ?? loc("Not set"))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(recording ? Theme.onAccent : (current == nil ? Color.secondary : Color.primary))
                    .padding(.horizontal, 10).padding(.vertical, 4).frame(minWidth: 74)
                    .background(recording ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.08)), in: RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.pressable)
            .accessibilityLabel("\(action.title) shortcut, \(current?.display ?? "not set")")
            Button { save(.cleared) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .buttonStyle(.plain).help("Clear shortcut").frame(width: 16)
                .opacity(current != nil && !recording ? 1 : 0).allowsHitTesting(current != nil && !recording)
        }
        .onDisappear(perform: stop)
    }
    private func toggle() { recording ? stop() : start() }
    private func start() {
        message = nil; recording = true; store.recordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { handle(event) }
            return nil
        }
    }
    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil; recording = false; store.recordingShortcut = false
    }
    private func handle(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53 && flags.isEmpty { stop(); return }
        if event.keyCode == 51 && flags.isEmpty { save(.cleared); stop(); return }
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= Shortcut.control }
        if flags.contains(.option) { modifiers |= Shortcut.option }
        if flags.contains(.shift) { modifiers |= Shortcut.shift }
        if flags.contains(.command) { modifiers |= Shortcut.command }
        let shortcut = Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers)
        guard shortcut.isUsable else { message = "Add ⌃, ⌥ or ⌘"; stop(); return }
        if let other = ShortcutMap.conflict(shortcut, for: action, in: store.state.preferences.shortcuts) {
            message = "Already used for “\(other.title)”"; stop(); return
        }
        save(shortcut); stop()
    }
    private func save(_ shortcut: Shortcut) {
        message = nil
        var saved = store.state.preferences.shortcuts ?? [:]
        // Setting back the default needs no entry; clearing a default must be remembered.
        if shortcut == action.defaultShortcut { saved.removeValue(forKey: action.rawValue) } else { saved[action.rawValue] = shortcut }
        store.state.preferences.shortcuts = saved.isEmpty ? nil : saved
    }
}
