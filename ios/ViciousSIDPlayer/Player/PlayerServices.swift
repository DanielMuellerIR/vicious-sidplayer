import Foundation
import ViciousSIDPlayerCore

// Ablage fuer die Bausteine, die Bibliothek und Wiedergabe brauchen, die aber
// nicht ins `AppModel` selbst gehoeren.
//
// WARUM DIESE DATEI ueberhaupt existiert:
// `AppModel+Library.swift` und `AppModel+Playback.swift` sind Swift-Extensions,
// und Extensions duerfen keine gespeicherten Eigenschaften hinzufuegen. Beide
// brauchen aber langlebigen Zustand — die geoeffnete Bibliothek, die beiden
// System-Controller, den Hintergrund-Timer. Diese Sachen liegen deshalb hier in
// einem eigenen Objekt, das ueber `model.services` erreichbar ist.
//
// WARUM KEIN SINGLETON:
// Im laufenden Programm gibt es genau ein `AppModel` (der App-Einstiegspunkt
// erzeugt es als `@StateObject`). Ein `static let shared` waere also fast
// richtig — aber SwiftUI-Previews und Tests koennen weitere Modelle bauen, und
// die duerfen sich weder Bibliothek noch Now-Playing-Zustand teilen. Deshalb
// haelt jedes Modell seinen eigenen Satz: `AppModel.services` ist eine
// gespeicherte Eigenschaft und lebt und stirbt mit dem Modell.
@MainActor
final class PlayerServices {

    /// Die Musikbibliothek an ihrem echten Ort (`Documents/` plus interner
    /// Support-Ordner fuer Index und Caches). `nil` heisst: das System hat die
    /// Ordner nicht herausgerueckt — dann kann die App nur noch eine
    /// Fehlermeldung zeigen, raten waere schlimmer.
    let library: MusicLibrary?
    let refreshLibraryIndex: @Sendable (MusicLibrary) async throws -> Void

    init(
        library: MusicLibrary? = MusicLibrary.standard(),
        refreshLibraryIndex: @escaping @Sendable (MusicLibrary) async throws -> Void = { try $0.refresh() }
    ) {
        self.library = library
        self.refreshLibraryIndex = refreshLibraryIndex
    }

    /// Kategorie, Unterbrechungen (Anruf), Routenwechsel (Kopfhoerer raus).
    let audioSession = AudioSessionController()

    /// Sperrbildschirm, Kontrollzentrum, AirPods-Tasten.
    let nowPlaying = NowPlayingController()

    /// Wurde `start()` schon einmal ausgefuehrt? `start()` muss idempotent sein,
    /// weil SwiftUI `onAppear`/`task` mehrfach ausloesen kann.
    var didStart = false

    /// Der sparsame 1-Hz-Lauf, der Auto-Next und den Sperrbildschirm bedient.
    /// Haengt bewusst NICHT an der Szenenphase — er muss bei ausgeschaltetem
    /// Display weiterlaufen, sonst endet die Wiedergabe am ersten Songende.
    var playbackLoop: Task<Void, Never>?

    /// Laeuft gerade ein Bibliotheks-Abgleich? Verhindert, dass mehrere Scans
    /// derselben Sammlung nebeneinander laufen (z.B. App-Start plus sofortiger
    /// Wechsel in den Vordergrund).
    var libraryReloadTask: Task<Void, Never>?
    /// Nach dem laufenden Snapshot oder Scan muss das Dateisystem erneut gelesen werden.
    var libraryReloadPendingScan = false
    /// Aktuell wird nur der bereits vom Import aktualisierte Index aufbereitet.
    var libraryReloadReusingIndex = false

    /// Laufender Ladevorgang der HVSC-Songlaengen-Datenbank.
    var songlengthLoadTask: Task<Void, Never>?
    /// Laufender Ladevorgang der STIL-Datei; genau einer zur Zeit.
    var stilLoadTask: Task<Void, Never>?

    // Griff und Zaehler je Import. Ohne sie lief der Kopiervorgang als
    // losgelassener `Task.detached`: Zwei kurz aufeinanderfolgende Auswahlen
    // schrieben beide dasselbe Ziel, und der LANGSAMERE gewann — die App
    // arbeitete danach mit einer anderen Datei als der zuletzt gewaehlten
    //. Der Zaehler entwertet den aelteren Auftrag,
    // der Griff erzwingt die Reihenfolge der Schreibvorgaenge.
    /// Laufende Uebernahme einer gewaehlten Songlaengen-Datenbank.
    var songlengthImportTask: Task<Void, Never>?
    /// Nummer des juengsten Songlaengen-Imports; nur er darf noch wirken.
    var songlengthImportGeneration = 0
    /// Laufende Uebernahme einer gewaehlten STIL-Datei.
    var stilImportTask: Task<Void, Never>?
    /// Nummer des juengsten STIL-Imports; nur er darf noch wirken.
    var stilImportGeneration = 0

    /// Liest die ausgewaehlte Metadaten-Datei fuer STIL und Songlaengen.
    ///
    /// Im Programm ist das ein normaler Dateizugriff. Tests duerfen hier eine
    /// kontrollierte Sperre einsetzen, damit zwei schnelle Auswahlen garantiert
    /// in der fehleranfaelligen Reihenfolge zusammentreffen.
    var importDataLoader: @Sendable (URL) async throws -> Data = { url in
        try Data(contentsOf: url)
    }

    /// Letzter gespeicherter 5-Sekunden-Abschnitt der Sitzung. Ohne diese
    /// Drosselung schriebe die App im Sekundentakt in die Benutzereinstellungen.
    var lastSessionBucket = -1

    /// Laeuft gerade ein „Bibliothek zuruecksetzen"? Das Loeschen passiert im
    /// Hintergrund; ohne diesen Griff haette der Vorgang kein erkennbares Ende.
    var resetTask: Task<Void, Never>?

    /// Noch nicht begonnene Import-Auftraege. Es laeuft immer nur einer;
    /// waehlt der Nutzer mehrere Ordner auf einmal, warten die uebrigen hier.
    var pendingImportJobs: [PendingImportJob] = []

    /// Optionaler Beobachter des synchronen Fortschritts auf dem Import-Task.
    var libraryImportProgressObserver: LibraryImporter.ProgressHandler?

    /// Von aussen hereingereichte Dateien (`handleIncomingFile`), die iOS als
    /// Kopie in `Documents/Inbox/` abgelegt hat. Nach erfolgreichem Import
    /// werden genau diese Kopien wieder aufgeraeumt — sonst zaehlte der
    /// naechste Bibliotheks-Abgleich sie als eigene „Inbox/…"-Titel doppelt.
    var pendingInboxCleanup: [URL] = []

    /// Laufende Summe ueber alle Auftraege der aktuellen Import-Aktion.
    var importTally = ImportTally()

}
