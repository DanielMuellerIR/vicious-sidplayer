import Foundation
import XCTest
@testable import ViciousSIDPlayerCore

final class CoreLocalizationTests: XCTestCase {
    func testBundledEnglishGermanAndLanguageFallback() throws {
        let english = try XCTUnwrap(CoreLocalization.languageBundle(preferences: ["en-GB", "de"]))
        let german = try XCTUnwrap(CoreLocalization.languageBundle(preferences: ["de-CH", "en-US"]))

        let key = "Unbekannter Titel"
        XCTAssertEqual(english.localizedString(forKey: key, value: "", table: nil), "Unknown title")
        XCTAssertEqual(german.localizedString(forKey: key, value: "", table: nil), key)
        for languages in [["fr-FR", "de"], ["ja"], ["C"], ["deu"], []] {
            let fallback = try XCTUnwrap(CoreLocalization.languageBundle(preferences: languages))
            XCTAssertEqual(fallback.localizedString(forKey: key, value: "", table: nil), "Unknown title")
        }
        XCTAssertEqual(
            english.localizedString(forKey: "Lesezeichen", value: "", table: nil),
            "Bookmarks"
        )
    }

    func testBothCatalogsCoverTheSameMessagesAndFormatArguments() throws {
        func catalog(_ language: String) throws -> [String: String] {
            let bundle = try XCTUnwrap(CoreLocalization.languageBundle(preferences: [language]))
            let url = bundle.bundleURL.appendingPathComponent("Localizable.strings")
            let table = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
            return try XCTUnwrap(table as? [String: String])
        }

        let german = try catalog("de")
        let english = try catalog("en")
        XCTAssertEqual(Set(german.keys), Set(english.keys))
        for (key, translation) in english {
            XCTAssertFalse(translation.isEmpty, key)
            XCTAssertEqual(german[key], key)
            let placeholder = #/%(?:@|lld|d|04X)/#
            XCTAssertEqual(
                key.matches(of: placeholder).map { $0.output },
                translation.matches(of: placeholder).map { $0.output }, key)
        }
    }

    func testFormatPreservesContentsOfNames() {
        let name = "50% – %@ / %d"
        let message = CoreLocalization.format("Titel nicht erreichbar: %@", name)
        XCTAssertEqual(
            message,
            CoreLocalization.languageCode == "de" ? "Titel nicht erreichbar: " + name : "Tune unavailable: " + name)
    }

    func testLinuxEnvironmentUsesMessageLocaleAndLanguageList() {
        let preferences = CoreLocalization.linuxLanguagePreferences
        XCTAssertEqual(preferences(["LANG": "de_DE.UTF-8"]), ["de_DE.UTF-8"])
        XCTAssertEqual(
            preferences(["LANG": "de_DE", "LC_MESSAGES": "en_GB", "LANGUAGE": "fr:de"]),
            ["fr", "de", "en_GB"]
        )
        XCTAssertEqual(preferences(["LC_ALL": "C.UTF-8", "LANGUAGE": "en"]), [])
    }
}
