import SwiftUI
import AppKit
import ViciousSIDPlayerCore

// Empfaengt Dateien, die per Doppelklick / "Oeffnen mit" aus dem Finder kommen.
// SwiftUI allein liefert solche File-Open-Events nicht an die View — dafuer
// braucht es einen klassischen NSApplicationDelegate mit application(_:open:).
final class AppDelegate: NSObject, NSApplicationDelegate {
    // Puffer: Bei Kaltstart (App war zu) feuert application(_:open:), BEVOR
    // MainView.onAppear seinen Observer registriert. Deshalb hier zwischenlagern
    // und beim Erscheinen der View nachziehen. (Alles Main-Thread -> static ok.)
    @MainActor static var pendingURLs: [URL] = []
    @MainActor static var prepareTermination: (() async -> Bool)?
    private var isTerminating = false
    /// Dasselbe fuer Fernsteuerbefehle aus dem URL-Schema.
    @MainActor static var pendingCommands: [RemoteCommand] = []

    // Die App-Appearance schon VOR dem Erzeugen des Fensters gemaess dem
    // gespeicherten Erscheinungsbild-Modus setzen, damit System-Controls
    // (Picker/Toggle) und die Titelleiste von Anfang an passend rendern (sonst
    // schwarzer Text auf dunklem App-Hintergrund = unlesbar). Auto (Default) =
    // keine Override (nil), AppKit folgt dann dem System. Theme-Wechsel zur
    // Laufzeit zieht MainView per applyAppearance nach.
    func applicationDidFinishLaunching(_ notification: Notification) {
        switch ThemeMode(storedValue: UserDefaults.standard.string(forKey: ThemeMode.userDefaultsKey)) {
        case .auto: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }

        // Bundle-Icon explizit setzen, damit About-Dialog und Dock IMMER unser Icon
        // zeigen — unabhaengig von einem evtl. veralteten macOS-Icon-Cache (der bei
        // wiederholten Dev-Builds derselben Bundle-ID sonst das generische Platzhalter-
        // Icon liefert).
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
            let icon = NSImage(contentsOf: iconURL)
        {
            NSApp.applicationIconImage = icon
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // Zwei Arten von URLs kommen hier an: Dateien (Doppelklick, "Oeffnen
        // mit") und Fernsteuerbefehle ueber das eigene Schema
        // ("open vicioussid://next"). Die Befehle werden geprueft, bevor sie
        // die App erreichen — siehe `RemoteCommand` im Core.
        var files: [URL] = []
        for url in urls {
            if url.isFileURL {
                files.append(url)
            } else if let command = RemoteCommand.parse(url) {
                AppDelegate.pendingCommands.append(command)
            }
            // Alles andere wird bewusst verworfen: Eine halb verstandene URL
            // auszufuehren waere schlimmer, als sie zu ignorieren.
        }

        if !files.isEmpty {
            AppDelegate.pendingURLs.append(contentsOf: files)
            // Warmstart (App lief schon): View hoert mit und zieht den Puffer sofort.
            NotificationCenter.default.post(name: NSNotification.Name("openSIDFiles"), object: nil)
        }
        if !AppDelegate.pendingCommands.isEmpty {
            NotificationCenter.default.post(name: NSNotification.Name("remoteCommands"), object: nil)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isTerminating else { return .terminateLater }
        guard let prepare = Self.prepareTermination else { return .terminateNow }
        isTerminating = true
        Task { @MainActor in
            let saved = await prepare()
            var terminate = saved
            if !saved {
                let alert = NSAlert()
                alert.messageText = CoreLocalization.string("Persönliche Daten konnten nicht gesichert werden.")
                alert.informativeText =
                    CoreLocalization.string(
                        "Die vorhandenen Dateien bleiben erhalten. Beim Beenden können die letzten Änderungen an Hörlisten, Verlauf, Lesezeichen, Notizen oder persönlichen Endzeiten verloren gehen."
                    )
                alert.addButton(withTitle: CoreLocalization.string("Zurück zur App"))
                alert.addButton(withTitle: CoreLocalization.string("Trotzdem beenden"))
                terminate = alert.runModal() == .alertSecondButtonReturn
            }
            self.isTerminating = false
            sender.reply(toApplicationShouldTerminate: terminate)
        }
        return .terminateLater
    }

    // Single-Window-App: schliesst man das Fenster, soll die App beenden
    // (kein verwaister Hintergrundprozess, der weiterspielt).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }
}

@main
enum PlayerMain {
    @MainActor static func main() {
        // AppKit würde bei „Französisch, Deutsch“ die zweite Sprache für
        // Standardmenüs wählen. Vor SwiftUI nur für diesen Prozess festlegen.
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleLanguages"] = [CoreLocalization.languageCode]
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        ViciousSIDPlayerApp.main()
    }
}

struct ViciousSIDPlayerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var updates = UpdateController()

    var body: some Scene {
        // Window (nicht WindowGroup): genau EIN Fenster. WindowGroup oeffnete beim
        // Datei-Open ein zweites Fenster mit eigener MainView/eigenem Coordinator
        // -> mehrere SIDs spielten gleichzeitig. Window verhindert das.
        Window("Vicious SID Player", id: "main") {
            MainView()
                .environment(\.locale, CoreLocalization.locale)
        }
        .commands {
            #if os(macOS)
                // Standard-"Über"-Eintrag ersetzen, damit Autor und Lizenz erscheinen.
                CommandGroup(replacing: .appInfo) {
                    Button(CoreLocalization.string("Über Vicious SID Player")) {
                        let credits = NSAttributedString(
                            string: CoreLocalization.string("Entwickelt von Daniel Müller.\n\n")
                                + CoreLocalization.string(
                                    "SID-/6502-Emulation portiert aus jsSID 0.9.1 von Hermit (Mihály Horváth).\n\n")
                                + CoreLocalization.string(
                                    "Lizenz: WTFPL (Do What The Fuck You Want To Public License).\n"),
                            attributes: [
                                .font: NSFont.systemFont(ofSize: 11),
                                .foregroundColor: NSColor.labelColor,
                            ]
                        )
                        NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: credits])
                    }
                }

                CommandGroup(after: .appInfo) {
                    Button(CoreLocalization.string("Nach Updates suchen…")) {
                        updates.checkForUpdates()
                    }
                    .disabled(!updates.canCheckForUpdates)
                }

                CommandMenu(CoreLocalization.string("Sammlung")) {
                    Button(CoreLocalization.string("Titel suchen")) {
                        NotificationCenter.default.post(name: NSNotification.Name("menuSearchLibrary"), object: nil)
                    }
                    .keyboardShortcut("f", modifiers: .command)
                    Divider()
                    ForEach(Array(LibrarySidebarPage.allCases.enumerated()), id: \.element) { index, page in
                        Button(page.title) {
                            NotificationCenter.default.post(
                                name: NSNotification.Name("menuCollectionPage"), object: page)
                        }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    }
                }

                CommandMenu(CoreLocalization.string("Wiedergabe")) {
                    Button(CoreLocalization.string("Abspielen / Stoppen")) {
                        NotificationCenter.default.post(name: NSNotification.Name("menuPlayStop"), object: nil)
                    }
                    .keyboardShortcut("p", modifiers: .command)

                    Button(CoreLocalization.string("Nächster Titel")) {
                        NotificationCenter.default.post(name: NSNotification.Name("menuNextTrack"), object: nil)
                    }
                    .keyboardShortcut(.rightArrow, modifiers: .command)

                    Button(CoreLocalization.string("Vorheriger Titel")) {
                        NotificationCenter.default.post(name: NSNotification.Name("menuPrevTrack"), object: nil)
                    }
                    .keyboardShortcut(.leftArrow, modifiers: .command)

                    Divider()

                    Button(CoreLocalization.string("Audio exportieren…")) {
                        NotificationCenter.default.post(name: NSNotification.Name("menuExportAudio"), object: nil)
                    }
                    .keyboardShortcut("e", modifiers: .command)

                    Divider()

                    Button(CoreLocalization.string("Mini-Player")) {
                        NotificationCenter.default.post(name: NSNotification.Name("menuToggleMiniPlayer"), object: nil)
                    }
                    .keyboardShortcut("m", modifiers: [.command, .option])

                    Button(CoreLocalization.string("Design umschalten")) {
                        NotificationCenter.default.post(name: NSNotification.Name("menuToggleTheme"), object: nil)
                    }
                    .keyboardShortcut("t", modifiers: .command)
                }
            #endif
        }

        // Einstellungen-Fenster (App-Menue -> "Einstellungen…", Cmd+,).
        // Aktuell nur der konfigurierbare Autoplay-Ordner (siehe SettingsView).
        Settings {
            SettingsView()
                .environment(\.locale, CoreLocalization.locale)
        }
    }
}
