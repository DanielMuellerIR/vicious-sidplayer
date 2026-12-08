import Foundation

public enum CoreLocalization {
    private final class ResourceAnchor: NSObject {}

    private static let localization: Bundle? = {
        #if os(Linux)
            let languages = linuxLanguagePreferences(environment: ProcessInfo.processInfo.environment)
        #else
            let languages = Locale.preferredLanguages
        #endif
        return languageBundle(preferences: languages)
    }()

    /// Sucht einen deutschen Quelltext in den Sprachressourcen des Players.
    public static func string(_ key: String) -> String {
        localization?.localizedString(forKey: key, value: key, table: nil) ?? key
    }

    static func languageBundle(preferences: [String]) -> Bundle? {
        // Alle Suchpfade werden vom laufenden Produkt abgeleitet. Der von
        // SwiftPM erzeugte Zugriff würde den absoluten Build-Pfad einbetten.
        let name = "ViciousSIDPlayer_ViciousSIDPlayerCore"
        let executableDirectory = Bundle.main.executableURL?.deletingLastPathComponent()
        #if os(Linux)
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
        var preferred = "de"
        for preference in preferences {
            let parts = preference.split { "-_.@".contains($0) }
            if let language = parts.first?.lowercased(), language == "de" || language == "en" {
                preferred = language
                break
            }
        }
        for candidate in candidates.compactMap({ $0 }) {
            let resources = Bundle(url: candidate)?.resourceURL ?? candidate
            for language in preferred == "de" ? ["de"] : [preferred, "de"] {
                if let bundle = Bundle(url: resources.appendingPathComponent("\(language).lproj")) {
                    return bundle
                }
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
