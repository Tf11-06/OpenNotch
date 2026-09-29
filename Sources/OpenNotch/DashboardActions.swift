import AppKit
import NotchCore

/// What the dashboard's launcher buttons and quick toggles do.
extension Store {
    func run(_ item: LauncherItem) {
        switch item.kind {
        case .app:
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.value) { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
            else { tell("This app is unavailable. Choose another in Settings → Dashboard → Launcher.") }
        case .url:
            if let url = LauncherItem.safeURL(item.value) { NSWorkspace.shared.open(url) }
            else { tell("That address can't be opened. Check it in Settings → Dashboard → Launcher.") }
        case .shortcut:
            Task {
                do { _ = try await Command.run("/usr/bin/shortcuts", ["run", item.value], timeout: 60) }
                catch { tell(loc("Shortcut “%@” didn't run: %@", item.value, error.localizedDescription)) }
            }
        }
    }
    /// Names of the user's shortcuts (for the picker); empty if the Shortcuts app isn't available.
    func shortcutNames() async -> [String] {
        guard let out = try? await Command.run("/usr/bin/shortcuts", ["list"], timeout: 10) else { return [] }
        return out.split(separator: "\n").map(String.init).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
    func isOn(_ toggle: QuickToggle) -> Bool {
        switch toggle {
        case .keepAwake: return awakeEnabled
        case .keepOpen: return pinned
        case .mirror: return mirrorOn
        default: return false
        }
    }
    func run(_ toggle: QuickToggle) {
        switch toggle {
        case .keepAwake: toggleAwake()
        case .keepOpen: pinned.toggle()
        case .shelf: select(.shelf)
        case .settings: showSettings?()
        case .mirror: mirrorOn.toggle()
        case .darkMode:
            script("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode", done: "Appearance switched")
        case .mute:
            script("set volume output muted (not (output muted of (get volume settings)))", done: nil)
        case .sleepDisplay:
            Task { _ = try? await Command.run("/usr/bin/pmset", ["displaysleepnow"], timeout: 5) }
        case .screenSaver:
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"), configuration: .init())
        }
    }
    private func script(_ source: String, done: String?) {
        Task {
            do { _ = try await Command.run("/usr/bin/osascript", ["-e", source], timeout: 10); if let done { tell(done) } }
            catch { tell(error.localizedDescription) }
        }
    }
    /// opennotch://profile/<name>: for a Shortcuts "When Focus turns on" automation.
    func applyProfile(named name: String) {
        if let profile = StatePolicy.profile(named: name, in: state.preferences.profiles) { applyProfile(profile) }
        else { tell(loc("No profile named “%@”", name)) }
    }
}

/// Notes: formatting through the focused editor, and a one-way copy into Apple Notes.
extension Store {
    /// Applies a formatting style to the note editor that has the keyboard (selection-aware, undoable).
    /// The note editor: the last multi-line text view that had the selection. Clicking a toolbar button moves
    /// focus off it, so it is remembered when its selection changes rather than looked up at click time.
    private var focusedEditor: NSTextView? {
        guard let view = lastEditor, view.window != nil, view.isEditable else { return nil }
        return view
    }
    func trackEditors() {
        NotificationCenter.default.addObserver(forName: NSTextView.didChangeSelectionNotification, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                if let view = note.object as? NSTextView, view.isEditable, !view.isFieldEditor { self?.lastEditor = view }
            }
        }
    }
    func format(_ style: NoteMarkdown.Style) {
        guard let view = focusedEditor, let id = selectedNoteID, let index = state.notes.firstIndex(where: { $0.id == id }) else { tell("Click into the note first."); return }
        // Edit the note itself: SwiftUI's editor takes its text from the note and ignores programmatic changes to its view.
        let body = state.notes[index].body
        let edit = NoteMarkdown.edit(style, in: body, selection: view.selectedRange())   // clamps to the text itself
        state.notes[index].body = (body as NSString).replacingCharacters(in: edit.range, with: edit.text)
        state.notes[index].updated = Date()
        DispatchQueue.main.async {
            view.window?.makeFirstResponder(view)
            view.setSelectedRange(edit.selection)
        }
    }
    /// Starts system Dictation into the note editor (Edit ▸ Start Dictation); no extra permission needed here.
    func dictateIntoNote() {
        guard let view = focusedEditor else { tell("Click into the note first."); return }
        view.window?.makeFirstResponder(view)
        NSApp.sendAction(Selector(("startDictation:")), to: view, from: nil)
    }
    /// Creates (or updates) this note in Apple Notes. Asks macOS once for permission to control Notes.
    func sendToAppleNotes(_ id: UUID) {
        guard let index = state.notes.firstIndex(where: { $0.id == id }) else { return }
        let note = state.notes[index]
        let html = NoteMarkdown.html(title: note.title.isEmpty ? loc("Untitled") : note.title, body: note.body)
        let script = """
        on run argv
            set theBody to item 1 of argv
            set theID to item 2 of argv
            tell application "Notes"
                if theID is not "" then
                    try
                        set body of note id theID to theBody
                        return theID
                    end try
                end if
                set n to make new note with properties {body:theBody}
                return id of n
            end tell
        end run
        """
        Task {
            do {
                let result = try await Command.run("/usr/bin/osascript", ["-e", script, html, note.appleNoteID ?? ""], timeout: 30)
                if let i = state.notes.firstIndex(where: { $0.id == id }) { state.notes[i].appleNoteID = result.isEmpty ? nil : result }
                tell(note.appleNoteID == nil ? "Sent to Apple Notes" : "Updated in Apple Notes")
            } catch { tell(loc("Apple Notes didn't accept the note: %@", error.localizedDescription)) }
        }
    }
}
