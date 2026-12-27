import Foundation

public enum CoreLocalization {
    private final class ResourceAnchor: NSObject {}

    // Die erste Sprache entscheidet für den gesamten Prozess. Die übliche
    // Bundle-Aushandlung würde bei Französisch vor Deutsch Deutsch wählen.
    private static let preferences: [String] = {
        #if os(Windows)
            let languages =
                ProcessInfo.processInfo.environment["VICIOUS_SID_LANGUAGE"].map { [$0] }
                ?? Locale.preferredLanguages
        #elseif os(Linux)
            let languages = linuxLanguagePreferences(environment: ProcessInfo.processInfo.environment)
        #else
            let languages = Locale.preferredLanguages
        #endif
        return languages
    }()

    public static let languageCode = languageCode(for: preferences)
    public static let locale = Locale(identifier: languageCode)
    private static let localization = languageBundle(preferences: preferences)

    private static func languageCode(for preferences: [String]) -> String {
        let language = preferences.first?.prefix { !"-_.@".contains($0) }
        return language?.lowercased() == "de" ? "de" : "en"
    }

    /// Sucht einen deutschen Quelltext in den Sprachressourcen des Players.
    public static func string(_ key: String) -> String {
        localization?.localizedString(forKey: key, value: key, table: nil) ?? key
    }

    /// Die Werte für %@ bleiben Daten, auch wenn etwa ein Dateiname selbst
    /// Prozentzeichen oder Platzhalter enthält.
    public static func format(_ key: StaticString, _ values: CustomStringConvertible...) -> String {
        String(format: string(key.description), arguments: values.map(\.description))
    }

    static func languageBundle(preferences: [String]) -> Bundle? {
        // Alle Suchpfade werden vom laufenden Produkt abgeleitet. Der von
        // SwiftPM erzeugte Zugriff würde den absoluten Build-Pfad einbetten.
        let name = "ViciousSIDPlayer_ViciousSIDPlayerCore"
        let executableDirectory = Bundle.main.executableURL?.deletingLastPathComponent()
        #if os(Linux) || os(Windows)
            let candidates = [
                executableDirectory?.appendingPathComponent("\(name).resources"),
                executableDirectory?.deletingLastPathComponent()
                    .appendingPathComponent("share/vicious-sid/\(name).resources"),
            ]
        #else
            let owner = Bundle(for: ResourceAnchor.self)
            let candidates = [
                Bundle.main.resourceURL?.appendingPathComponent("\(name).bundle"),
                owner.resourceURL?.appendingPathComponent("\(name).bundle"),
                owner.bundleURL.deletingLastPathComponent().appendingPathComponent("\(name).bundle"),
                executableDirectory?.appendingPathComponent("\(name).bundle"),
            ]
        #endif
        let language = languageCode(for: preferences)
        for candidate in candidates.compactMap({ $0 }) {
            let resources = Bundle(url: candidate)?.resourceURL ?? candidate
            if let bundle = Bundle(url: resources.appendingPathComponent("\(language).lproj")) {
                return bundle
            }
        }
        return nil
    }

    static func linuxLanguagePreferences(environment: [String: String]) -> [String] {
        // Foundation kann auf Linux die Standardsprache liefern, auch wenn
        // die Prozessumgebung ausdrücklich Deutsch anfordert.
        let selected = ["LC_ALL", "LC_MESSAGES", "LANG"]
            .compactMap { environment[$0] }
            .first { !$0.isEmpty }
        let base = selected?.split(separator: ".").first?.uppercased()
        if base == "C" || base == "POSIX" { return [] }
        let languages = environment["LANGUAGE"]?.split(separator: ":").map(String.init) ?? []
        return languages + (selected.map { [$0] } ?? [])
    }
}
