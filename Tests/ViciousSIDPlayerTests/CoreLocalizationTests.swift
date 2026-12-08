import Foundation
import XCTest
@testable import ViciousSIDPlayerCore

final class CoreLocalizationTests: XCTestCase {
    func testBundledEnglishGermanAndLanguageFallback() throws {
        let english = try XCTUnwrap(CoreLocalization.languageBundle(preferences: ["fr-FR", "en-GB", "de"]))
        let german = try XCTUnwrap(CoreLocalization.languageBundle(preferences: ["de-CH", "en-US"]))
        let fallback = try XCTUnwrap(CoreLocalization.languageBundle(preferences: ["ja"]))
        let key = "Unbekannter Titel"
        XCTAssertEqual(english.localizedString(forKey: key, value: "", table: nil), "Unknown title")
        XCTAssertEqual(german.localizedString(forKey: key, value: "", table: nil), key)
        XCTAssertEqual(fallback.localizedString(forKey: key, value: "", table: nil), key)
        XCTAssertEqual(
            english.localizedString(forKey: "Lesezeichen", value: "", table: nil),
            "Bookmarks"
        )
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
