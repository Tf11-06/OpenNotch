import Foundation

/// Things a global keyboard shortcut can do.
public enum ShortcutAction: String, CaseIterable, Identifiable, Codable {
    case toggle, nextModule, previousModule, pin, snooze
    public var id: String { rawValue }
    public var title: String { loc(englishTitle) }
    var englishTitle: String {
        switch self {
        case .toggle: return "Open or close the notch"
        case .nextModule: return "Next module"
        case .previousModule: return "Previous module"
        case .pin: return "Pin the notch open"
        case .snooze: return "Snooze for an hour"
        }
    }
    public var detail: String? { englishDetail.map { loc($0) } }
    var englishDetail: String? {
        switch self {
        case .nextModule, .previousModule: return "Opens the notch if it's closed"
        case .pin: return "Keeps it open until you unpin it"
        case .snooze: return "No peeks and no hover-opening; click to open"
        case .toggle: return nil
        }
    }
    public var symbol: String {
        switch self {
        case .toggle: return "keyboard"
        case .nextModule: return "chevron.right"
        case .previousModule: return "chevron.left"
        case .pin: return "pin"
        case .snooze: return "moon.zzz"
        }
    }
    /// Only opening and closing has a default; the others stay off until you record one.
    public var defaultShortcut: Shortcut? { self == .toggle ? Shortcut(keyCode: 49, modifiers: Shortcut.control | Shortcut.option) : nil }
}

/// A key with modifiers, in Carbon's terms (what RegisterEventHotKey takes). A nil key means "cleared".
public struct Shortcut: Codable, Equatable {
    public var keyCode: UInt32?
    public var modifiers: UInt32
    public init(keyCode: UInt32?, modifiers: UInt32 = 0) { self.keyCode = keyCode; self.modifiers = modifiers }
    public static let cleared = Shortcut(keyCode: nil)

    public static let command: UInt32 = 0x100, shift: UInt32 = 0x200, option: UInt32 = 0x800, control: UInt32 = 0x1000

    /// A global shortcut needs Command, Control or Option (Shift alone would swallow ordinary typing), or a function key.
    public var isUsable: Bool {
        guard let keyCode else { return false }
        return modifiers & (Self.command | Self.control | Self.option) != 0 || Self.functionKeys.contains(keyCode)
    }
    /// Apple's order: ⌃⌥⇧⌘, then the key.
    public var display: String {
        guard let keyCode else { return "Not set" }
        var text = ""
        if modifiers & Self.control != 0 { text += "⌃" }
        if modifiers & Self.option != 0 { text += "⌥" }
        if modifiers & Self.shift != 0 { text += "⇧" }
        if modifiers & Self.command != 0 { text += "⌘" }
        return text + (Self.keyNames[keyCode] ?? "Key \(keyCode)")
    }
    static let functionKeys: Set<UInt32> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    static let keyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
        16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
        30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
        44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`", 51: "⌫", 53: "⎋",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
}

public enum ShortcutMap {
    /// The shortcut in effect for every action: a saved choice (including "cleared"), else the default.
    public static func resolve(_ saved: [String: Shortcut]?) -> [ShortcutAction: Shortcut] {
        var result: [ShortcutAction: Shortcut] = [:]
        for action in ShortcutAction.allCases {
            if let choice = saved?[action.rawValue] { if choice.keyCode != nil { result[action] = choice } }
            else if let fallback = action.defaultShortcut { result[action] = fallback }
        }
        return result
    }
    /// The other action already using this shortcut, if any.
    public static func conflict(_ shortcut: Shortcut, for action: ShortcutAction, in saved: [String: Shortcut]?) -> ShortcutAction? {
        resolve(saved).first { $0.key != action && $0.value == shortcut }?.key
    }
}
