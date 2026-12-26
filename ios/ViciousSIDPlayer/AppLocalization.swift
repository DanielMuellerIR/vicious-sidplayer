import Foundation
import ViciousSIDPlayerCore

enum AppLocalization {
    static let locale = CoreLocalization.locale

    // Foundation-Texte verwenden dieselbe Sprachwahl wie SwiftUI und der Core,
    // auch wenn iOS eine andere unterstützte Zweitsprache bevorzugt.
    private static let bundle =
        Bundle.main
        .url(forResource: CoreLocalization.languageCode, withExtension: "lproj")
        .flatMap(Bundle.init(url:)) ?? .main

    static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: bundle, locale: locale)
    }
}
