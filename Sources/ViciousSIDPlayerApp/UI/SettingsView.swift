import SwiftUI
import ViciousSIDPlayerCore
#if canImport(AppKit)
    import AppKit
#endif

// Einstellungen-Fenster (App-Menue -> "Einstellungen…", Cmd+,).
// Optionen: das Erscheinungsbild (Auto/Hell/Dunkel) und der Autoplay-Ordner,
// aus dem die App beim Start ihre Playlist baut (rekursiv, inkl. Unterordner).
// Beide Werte landen via @AppStorage in UserDefaults — MainView beobachtet
// dieselben Keys und reagiert auf Aenderungen sofort.
struct SettingsView: View {
    // "" = nicht gesetzt -> Standard-Ordner ~/Music/Vicious SID Player/
    @AppStorage("autoplayFolderPath") private var autoplayFolderPath = ""
    // Erscheinungsbild-Modus; "auto" (Default) folgt dem System-Dark/Light-Modus.
    @AppStorage(ThemeMode.userDefaultsKey) private var themeModeRaw = ThemeMode.auto.rawValue
    // Pfad zur HVSC-Songlengths.md5 ("" = automatisch im/ueber dem Autoplay-
    // Ordner suchen: DOCUMENTS/Songlengths.md5). MainView beobachtet den Key.
    @AppStorage("songlengthsPath") private var songlengthsPath = ""
    // Pfad zur HVSC-STIL.txt ("" = automatisch im/ueber dem Autoplay-Ordner
    // suchen: DOCUMENTS/STIL.txt). MainView beobachtet den Key.
    @AppStorage("stilPath") private var stilPath = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(CoreLocalization.string("Erscheinungsbild"))
                .font(.headline)
            Picker("", selection: $themeModeRaw) {
                Text(CoreLocalization.string("Automatisch")).tag(ThemeMode.auto.rawValue)
                Text(CoreLocalization.string("Hell")).tag(ThemeMode.light.rawValue)
                Text(CoreLocalization.string("Dunkel")).tag(ThemeMode.dark.rawValue)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(
                CoreLocalization.string(
                    "Automatisch folgt dem Hell/Dunkel-Modus von macOS. Cmd+T im Player schaltet fest auf Hell bzw. Dunkel um."
                )
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            Divider()
                .padding(.vertical, 4)

            Text(CoreLocalization.string("Autoplay-Ordner"))
                .font(.headline)
            Text(
                CoreLocalization.format(
                    "Aus diesem Ordner (inkl. Unterordner) baut die App beim Start ihre Playlist. Ohne eigene Auswahl wird ~/%@/ verwendet.",
                    AutoplayFolder.defaultRelativePath)
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text(displayPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(displayPath)
                Spacer()
                Button(CoreLocalization.string("Auswählen…"), action: chooseFolder)
                    .help(CoreLocalization.string("Eigenen Autoplay-Ordner festlegen"))
                if !autoplayFolderPath.isEmpty {
                    Button(CoreLocalization.string("Standard"), action: { autoplayFolderPath = "" })
                        .help(
                            CoreLocalization.format(
                                "Zurück zum Standard-Ordner ~/%@/", AutoplayFolder.defaultRelativePath))
                }
            }

            // Warnhinweis, falls der konfigurierte Ordner (noch/nicht mehr) fehlt.
            if !autoplayFolderPath.isEmpty && !configuredFolderExists {
                Label(
                    CoreLocalization.string("Ordner existiert nicht — es wird der Standard-Ordner verwendet."),
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption)
                .foregroundColor(.orange)
            }

            Divider()
                .padding(.vertical, 4)

            Text(CoreLocalization.string("Songlängen (HVSC-Datenbank)"))
                .font(.headline)
            Text(
                CoreLocalization.string(
                    "Die Songlengths.md5 aus der High Voltage SID Collection liefert echte Spieldauern (Scrubber, Auto-Next). Ohne Angabe wird sie automatisch unter DOCUMENTS/ im Autoplay-Ordner gesucht. Für Songs ohne Eintrag berechnet die App die Länge beim ersten Abspielen im Hintergrund (sofern der Song in Stille endet) und merkt sie sich."
                )
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text(displaySonglengthsPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(displaySonglengthsPath)
                Spacer()
                Button(CoreLocalization.string("Auswählen…"), action: chooseSonglengthsFile)
                    .help(CoreLocalization.string("Songlengths.md5 manuell festlegen"))
                if !songlengthsPath.isEmpty {
                    Button(CoreLocalization.string("Automatisch"), action: { songlengthsPath = "" })
                        .help(CoreLocalization.string("Zurück zur automatischen Suche im Autoplay-Ordner"))
                }
            }

            Divider()
                .padding(.vertical, 4)

            Text(CoreLocalization.string("Titel-Anmerkungen (HVSC-STIL)"))
                .font(.headline)
            Text(
                CoreLocalization.string(
                    "Die STIL.txt der High Voltage SID Collection sammelt, was im SID-Dateikopf keinen Platz hat: welche Vorlage ein Tune covert, wer die Melodie geschrieben hat, Anmerkungen zu einzelnen Subtunes. Ohne Angabe wird sie automatisch unter DOCUMENTS/ im Autoplay-Ordner gesucht. Zugeordnet wird über den Pfad des Titels unterhalb der HVSC-Wurzel — bei einer Auswahl außerhalb der Sammlung bleibt die Anzeige deshalb leer."
                )
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text(displaySTILPath)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(displaySTILPath)
                Spacer()
                Button(CoreLocalization.string("Auswählen…"), action: chooseSTILFile)
                    .help(CoreLocalization.string("STIL.txt manuell festlegen"))
                if !stilPath.isEmpty {
                    Button(CoreLocalization.string("Automatisch"), action: { stilPath = "" })
                        .help(CoreLocalization.string("Zurück zur automatischen Suche im Autoplay-Ordner"))
                }
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    // Anzeige-Pfad: konfigurierter Ordner oder der Standard (mit ~-Kurzform).
    private var displayPath: String {
        if autoplayFolderPath.isEmpty {
            return "~/\(AutoplayFolder.defaultRelativePath)/"
        }
        return (autoplayFolderPath as NSString).abbreviatingWithTildeInPath
    }

    private var configuredFolderExists: Bool {
        var isDir: ObjCBool = false
        let expanded = (autoplayFolderPath as NSString).expandingTildeInPath
        return FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) && isDir.boolValue
    }

    // Anzeige der Songlengths-Quelle: konfigurierte Datei oder Auto-Fund-Status.
    private var displaySonglengthsPath: String {
        if !songlengthsPath.isEmpty {
            return (songlengthsPath as NSString).abbreviatingWithTildeInPath
        }
        let fm = FileManager.default
        if let folder = AutoplayFolder.resolve(configuredPath: autoplayFolderPath, fm: fm),
            let found = SonglengthDB.autodetect(nearFolder: folder, fm: fm)
        {
            return CoreLocalization.string("Automatisch: ") + (found.path as NSString).abbreviatingWithTildeInPath
        }
        return CoreLocalization.string("Automatisch: keine gefunden")
    }

    // Anzeige der STIL-Quelle: konfigurierte Datei oder Auto-Fund-Status.
    private var displaySTILPath: String {
        if !stilPath.isEmpty {
            return (stilPath as NSString).abbreviatingWithTildeInPath
        }
        let fm = FileManager.default
        if let folder = AutoplayFolder.resolve(configuredPath: autoplayFolderPath, fm: fm),
            let found = STILDatabase.autodetect(nearFolder: folder, fm: fm)
        {
            return CoreLocalization.string("Automatisch: ") + (found.path as NSString).abbreviatingWithTildeInPath
        }
        return CoreLocalization.string("Automatisch: keine gefunden")
    }

    // Datei-Auswahl fuer die STIL.txt.
    private func chooseSTILFile() {
        #if canImport(AppKit)
            let panel = NSOpenPanel()
            panel.canChooseDirectories = false
            panel.canChooseFiles = true
            panel.allowsMultipleSelection = false
            panel.prompt = CoreLocalization.string("Auswählen")
            panel.message = CoreLocalization.string("STIL.txt aus der HVSC wählen (DOCUMENTS/STIL.txt)")
            if panel.runModal() == .OK, let url = panel.url {
                stilPath = url.path
            }
        #endif
    }

    // Datei-Auswahl fuer die Songlengths.md5.
    private func chooseSonglengthsFile() {
        #if canImport(AppKit)
            let panel = NSOpenPanel()
            panel.canChooseDirectories = false
            panel.canChooseFiles = true
            panel.allowsMultipleSelection = false
            panel.prompt = CoreLocalization.string("Auswählen")
            panel.message = CoreLocalization.string("Songlengths.md5 aus der HVSC wählen (DOCUMENTS/Songlengths.md5)")
            if panel.runModal() == .OK, let url = panel.url {
                songlengthsPath = url.path
            }
        #endif
    }

    // Ordner-Auswahl ueber das System-Panel; nur Verzeichnisse waehlbar.
    private func chooseFolder() {
        #if canImport(AppKit)
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.prompt = CoreLocalization.string("Auswählen")
            panel.message = CoreLocalization.string("Ordner mit .sid-Dateien für die Start-Playlist wählen")
            if !autoplayFolderPath.isEmpty {
                let expanded = (autoplayFolderPath as NSString).expandingTildeInPath
                panel.directoryURL = URL(fileURLWithPath: expanded, isDirectory: true)
            }
            if panel.runModal() == .OK, let url = panel.url {
                autoplayFolderPath = url.path
            }
        #endif
    }
}
