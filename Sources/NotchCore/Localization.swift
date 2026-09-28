import Foundation

/// The app's display strings are English keys looked up in the main bundle's `Localizable.strings`
/// (`Resources/Localization/<language>.lproj`). A missing translation falls back to the English key itself.
public func loc(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: nil)
}

/// A translation with values filled in: `loc("%d files", 3)`. Keys use printf-style placeholders.
public func loc(_ format: String, _ arguments: CVarArg...) -> String {
    String(format: loc(format), locale: Locale.current, arguments: arguments)
}

/// Languages with a translation file, as (code, name in that language). English is the built-in default.
public enum AppLanguage {
    public static let supported: [(code: String, name: String)] = [
        ("en", "English"), ("es", "Español"), ("fr", "Français"), ("de", "Deutsch"), ("pt-BR", "Português (Brasil)"),
        ("it", "Italiano"), ("ja", "日本語"), ("zh-Hans", "简体中文"),
    ]
    /// The supported language that best matches the Mac's preferred languages (English if none does).
    public static func system(preferred: [String] = Locale.preferredLanguages) -> String {
        for language in preferred {
            let lower = language.lowercased()
            for (code, _) in supported {
                let base = code.lowercased()
                if lower == base || lower.hasPrefix(base + "-") { return code }
                if code == "zh-Hans" && (lower.hasPrefix("zh-hans") || lower == "zh" || lower.hasPrefix("zh-cn")) { return code }
                if code == "pt-BR" && lower.hasPrefix("pt") { return code }
            }
        }
        return "en"
    }
}
