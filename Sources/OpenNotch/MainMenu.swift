import AppKit
import NotchCore

/// The standard macOS menus. OpenNotch has no menu bar of its own (it lives in the notch), but AppKit routes
/// ⌘C, ⌘V, ⌘Z, ⌘A, ⌘, ⌘W and ⌘Q through the main menu, and the Edit menu also gives text fields Dictation and
/// Emoji & Symbols. Without it, copy and paste don't work in notes, to-dos and Settings.
@MainActor enum MainMenu {
    /// A standard item's title in the user's language, from AppKit's own strings when it has them.
    private static func system(_ key: String) -> String {
        let bundle = Bundle(for: NSApplication.self)
        let localized = bundle.localizedString(forKey: key, value: nil, table: "MenuCommands")
        return localized == key ? loc(key) : localized
    }
    static func install(target: AnyObject, settings: Selector, toggleHidden: Selector, quit: Selector) {
        let main = NSMenu()

        let appItem = NSMenuItem(); main.addItem(appItem)
        let app = NSMenu(title: "OpenNotch"); appItem.submenu = app
        app.addItem(withTitle: loc("About OpenNotch"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        let prefs = NSMenuItem(title: loc("Settings…"), action: settings, keyEquivalent: ","); prefs.target = target; app.addItem(prefs)
        let hide = NSMenuItem(title: loc("Hide / Show Notch"), action: toggleHidden, keyEquivalent: "h"); hide.keyEquivalentModifierMask = [.command, .option]; hide.target = target; app.addItem(hide)
        app.addItem(.separator())
        let exit = NSMenuItem(title: loc("Quit OpenNotch"), action: quit, keyEquivalent: "q"); exit.target = target; app.addItem(exit)

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: system("Edit")); editItem.submenu = edit
        edit.addItem(withTitle: system("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(title: system("Redo"), action: Selector(("redo:")), keyEquivalent: "z"); redo.keyEquivalentModifierMask = [.command, .shift]; edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(withTitle: system("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: system("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: system("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: system("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let windowItem = NSMenuItem(); main.addItem(windowItem)
        let window = NSMenu(title: system("Window")); windowItem.submenu = window
        window.addItem(withTitle: system("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: system("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.windowsMenu = window

        NSApp.mainMenu = main
    }
}
