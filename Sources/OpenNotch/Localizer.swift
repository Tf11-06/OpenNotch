import AppKit
import NotchCore

/// The interface language: chosen in Settings (or the first-run chooser), stored where AppKit reads it, and
/// picked up the next time the app starts.
enum Localizer {
    /// Makes the next launch use `code` (nil goes back to the Mac's language).
    static func apply(_ code: String?) {
        if let code { UserDefaults.standard.set([code], forKey: "AppleLanguages") }
        else { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
    }
    /// The language this run is actually showing.
    static var running: String {
        AppLanguage.system(preferred: Bundle.main.preferredLocalizations)
    }
    /// Quits and opens the app again (the new copy starts after this one has exited).
    @MainActor static func relaunch() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.7; /usr/bin/open -n \"$0\"", Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }
    /// First launch only: pick the language before the welcome. Returns true if the app is restarting.
    @MainActor static func askFirstRun(store: Store) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Language · Idioma · Langue · Sprache · 言語 · 语言"
        alert.informativeText = "You can change it later in Settings › General."
        alert.addButton(withTitle: "OK")
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 240, height: 26), pullsDown: false)
        let automatic = AppLanguage.system()
        popup.addItem(withTitle: "Mac language (\(AppLanguage.supported.first { $0.code == automatic }?.name ?? "English"))")
        AppLanguage.supported.forEach { popup.addItem(withTitle: $0.name) }
        alert.accessoryView = popup
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        let index = popup.indexOfSelectedItem
        let chosen: String? = index == 0 ? nil : AppLanguage.supported[index - 1].code
        store.state.preferences.language = chosen
        store.flush()
        let target = chosen ?? automatic
        guard target != running else { return false }
        relaunch()
        return true
    }
}
