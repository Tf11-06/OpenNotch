import XCTest
@testable import NotchCore

final class LocalizationTests: XCTestCase {
    func testSystemLanguageMatchesTheBestSupportedOne() {
        XCTAssertEqual(AppLanguage.system(preferred: ["es-419", "en-US"]), "es")
        XCTAssertEqual(AppLanguage.system(preferred: ["de-DE"]), "de")
        XCTAssertEqual(AppLanguage.system(preferred: ["fr-CA"]), "fr")
        XCTAssertEqual(AppLanguage.system(preferred: ["pt-PT"]), "pt-BR", "any Portuguese uses the Brazilian translation")
        XCTAssertEqual(AppLanguage.system(preferred: ["zh-Hans-CN"]), "zh-Hans")
        XCTAssertEqual(AppLanguage.system(preferred: ["ja-JP"]), "ja")
        XCTAssertEqual(AppLanguage.system(preferred: ["zh-Hant-TW"]), "en", "Traditional Chinese has no translation yet")
        XCTAssertEqual(AppLanguage.system(preferred: ["sv-SE", "it-IT"]), "it", "the first supported language in the list wins")
        XCTAssertEqual(AppLanguage.system(preferred: []), "en")
    }
    func testMissingTranslationsFallBackToEnglish() {
        XCTAssertEqual(loc("A phrase with no translation"), "A phrase with no translation")
        XCTAssertEqual(loc("%d files", 3), "3 files")
        XCTAssertEqual(loc("Copied %d of %d to %@", 2, 5, "Docs"), "Copied 2 of 5 to Docs")
    }
    func testEveryShippedLanguageHasAStringsFile() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization")
        for language in AppLanguage.supported {
            let file = root.appendingPathComponent("\(language.code).lproj/Localizable.strings")
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "missing \(language.code)")
        }
    }
    /// One bad quote makes macOS drop a whole strings file, so that language silently shows English everywhere.
    func testEveryStringsFileParses() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization")
        for language in AppLanguage.supported where language.code != "en" {
            let data = try Data(contentsOf: root.appendingPathComponent("\(language.code).lproj/Localizable.strings"))
            XCTAssertNoThrow(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String], "\(language.code) doesn't parse")
        }
    }
}
