import Foundation

// Der Bibliotheks-Index: welche SID-Dateien liegen unterhalb der Wurzel?
//
// WARUM RELATIVE PFADE ALS ID (das ist die wichtigste Entscheidung hier):
// Auf iOS bekommt der App-Container bei JEDER Neuinstallation eine neue UUID.
// Aus
//   /var/mobile/Containers/Data/Application/<UUID-A>/Documents/Tel_Jeroen/Cybernoid.sid
// wird nach dem naechsten Sideload
//   /var/mobile/Containers/Data/Application/<UUID-B>/Documents/Tel_Jeroen/Cybernoid.sid
// — dieselbe Datei, ein anderer absoluter Pfad. Wuerden Favoriten, Session-Restore
// oder der Index absolute URLs speichern, waeren sie nach jeder Neuinstallation
// wertlos. Deshalb ist die stabile ID eines Eintrags ausschliesslich sein Pfad
// RELATIV zur Bibliothekswurzel ("Tel_Jeroen/Cybernoid.sid"). Die absolute URL
// entsteht immer erst zur Laufzeit aus aktueller Wurzel + relativem Pfad.
//
// WARUM DER INDEX NIE DIE EINZIGE WAHRHEIT IST:
// Die Wurzel liegt auf iOS in `Documents/` und ist damit ueber die
// Finder-Dateifreigabe und die Dateien-App sichtbar. Der Nutzer kann dort
// jederzeit Ordner hineinziehen oder loeschen, ohne dass die App laeuft. Der
// Index ist deshalb nur eine schnelle Zwischenablage; `refresh()` gleicht ihn
// gegen das Dateisystem ab und meldet, was dazukam und was verschwand.

/// Ein Eintrag der Bibliothek — genau eine SID-Datei.
///
/// Der schnelle Dateiindex bleibt vom Headercache getrennt. Titel, Autor und
/// Chipangaben ergaenzt `LibraryMetadataCache` abseits des Hauptthreads; ein
/// Dateiscan wartet nicht auf das Parsen einer ganzen Sammlung.
public struct MusicLibraryEntry: Codable, Hashable, Sendable, Identifiable {
    /// Pfad relativ zur Bibliothekswurzel, immer mit "/" getrennt und ohne
    /// fuehrenden Schraegstrich. Das ist die stabile ID (siehe oben).
    public let relativePath: String

    /// Anzeigename fuer Listen: Dateiname ohne Endung.
    public let displayName: String

    /// Dateigroesse in Bytes — zusammen mit dem Datum der billige Vergleich,
    /// ob sich eine Datei von aussen veraendert hat.
    public let fileSize: Int

    /// Aenderungsdatum der Datei.
    public let modificationDate: Date

    public var id: String { relativePath }

    public init(relativePath: String, displayName: String, fileSize: Int, modificationDate: Date) {
        self.relativePath = relativePath
        self.displayName = displayName
        self.fileSize = fileSize
        self.modificationDate = modificationDate
    }

    /// Nach dem Lesen prüfen, ob der Scan noch zum gelesenen Inhalt passt.
    func matchesFile(_ url: URL) throws -> Bool {
        #if os(Windows)
            return try matchesWindowsFile(url)
        #else
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return values.fileSize == fileSize && values.contentModificationDate == modificationDate
        #endif
    }

    /// Die einzelnen Pfadbestandteile, z.B. ["Tel_Jeroen", "Cybernoid.sid"].
    public var pathComponents: [String] {
        relativePath.split(separator: "/").map(String.init)
    }

    /// Ordner, in dem die Datei liegt — relativ zur Wurzel.
    /// Leerer String heisst: direkt in der Wurzel.
    public var folderPath: String {
        pathComponents.dropLast().joined(separator: "/")
    }

    /// Dateiname mit Endung.
    public var fileName: String {
        pathComponents.last ?? relativePath
    }

    /// Absolute URL zur Laufzeit. Nie speichern — siehe Erklaerung oben.
    public func url(relativeTo root: URL) -> URL {
        var url = root
        for component in pathComponents {
            url.appendPathComponent(component)
        }
        return url
    }
}

/// Der auf Platte gespeicherte Index. Eigene Formatversion, damit ein spaeteres
/// Feld-Update den alten Index verwerfen kann, statt am Decoder zu scheitern.
public struct MusicLibraryIndex: Codable, Sendable, Equatable {
    public var formatVersion: Int
    public var entries: [MusicLibraryEntry]

    public init(formatVersion: Int = MusicLibrary.indexFormatVersion, entries: [MusicLibraryEntry] = []) {
        self.formatVersion = formatVersion
        self.entries = entries
    }
}

/// Ergebnis eines Abgleichs zwischen Index und Dateisystem.
public struct MusicLibraryChanges: Sendable, Equatable {
    /// Von aussen dazugekommen (Finder-Dateifreigabe, Dateien-App, Import).
    public let added: [MusicLibraryEntry]
    /// Von aussen geloescht — die Eintraege, wie sie im alten Index standen.
    public let removed: [MusicLibraryEntry]
    /// Gleicher relativer Pfad, aber andere Groesse oder anderes Datum.
    public let modified: [MusicLibraryEntry]

    public var isEmpty: Bool { added.isEmpty && removed.isEmpty && modified.isEmpty }

    public init(
        added: [MusicLibraryEntry] = [],
        removed: [MusicLibraryEntry] = [],
        modified: [MusicLibraryEntry] = []
    ) {
        self.added = added
        self.removed = removed
        self.modified = modified
    }
}

/// Ein Knoten des Ordnerbaums — genau das, was die Bibliotheks-Ansicht zum
/// Auf- und Zuklappen braucht. Wird aus den Eintraegen berechnet, nicht
/// gespeichert; die Wahrheit bleiben die relativen Pfade.
public struct MusicLibraryFolder: Sendable, Hashable, Identifiable {
    /// Pfad relativ zur Wurzel; leerer String = die Wurzel selbst.
    public let path: String
    /// Nur der Ordnername. Bei der Wurzel leer — wie sie heisst, entscheidet die UI.
    public let name: String
    /// Unterordner, alphabetisch.
    public let subfolders: [MusicLibraryFolder]
    /// Dateien, die DIREKT in diesem Ordner liegen (nicht in Unterordnern).
    public let entries: [MusicLibraryEntry]

    public var id: String { path }

    /// Anzahl aller Dateien in diesem Ordner UND allen Unterordnern.
    public var totalEntryCount: Int {
        entries.count + subfolders.reduce(0) { $0 + $1.totalEntryCount }
    }

    public init(
        path: String,
        name: String,
        subfolders: [MusicLibraryFolder],
        entries: [MusicLibraryEntry]
    ) {
        self.path = path
        self.name = name
        self.subfolders = subfolders
        self.entries = entries
    }
}

/// Fehler, die einen Bibliotheks-Scan als Ganzes unmoeglich machen.
///
/// Wichtig ist hier die Unterscheidung zu "leer": Ein Scan, der die Wurzel nicht
/// durchlaufen kann, darf NICHT wie eine leere Bibliothek aussehen — sonst
/// ersetzte `refresh()` den gueltigen Index durch nichts und meldete alle Titel
/// als von aussen geloescht.
public enum MusicLibraryError: LocalizedError, Sendable, Equatable {
    /// Der Bibliotheksordner liess sich nicht (vollstaendig) durchlaufen.
    case scanFailed(String)

    public var errorDescription: String? {
        switch self {
        case .scanFailed(let reason): reason
        }
    }
}

/// Die Musikbibliothek: Wurzelordner, rekursiver Scan, Index.
///
/// Alle Pfade sind injizierbar, damit Tests in einem temporaeren Verzeichnis
/// laufen koennen; `standard()` liefert die echten Orte aus `MusicLibraryLocation`.
///
/// Nebenlaeufigkeit: `@unchecked Sendable` mit einem `NSLock` um den Index —
/// dasselbe Muster wie beim `SongLengthCache`. Der Index darf aus Hintergrund-
/// Tasks (Import, Scan) und aus der UI gelesen werden.
public final class MusicLibrary: @unchecked Sendable {

    /// Vorgabe fuer den Dateinamen des Index im Support-Ordner. Bewusst NICHT in
    /// der Wurzel: dort wuerde ihn der Nutzer in der Dateifreigabe zwischen
    /// seiner Musik sehen.
    public static let defaultIndexFileName = "library-index.json"

    /// Ein eigener Index-Dateiname je Wurzel.
    ///
    /// Auf iOS gibt es genau eine Wurzel, dort genuegt die Vorgabe. Auf dem Mac
    /// ist der Ordner in den Einstellungen frei waehlbar — und dann waere ein
    /// gemeinsamer Index gefaehrlich: nach dem Umschalten von Sammlung A auf
    /// Sammlung B laedt `init` zuerst den gespeicherten Index von A. Scheitert
    /// der anschliessende Scan von B (Ordner weg, Rechte, Netzlaufwerk offline),
    /// zeigte die App die Titel von A an — mit URLs, die unter B zusammengesetzt
    /// werden und ins Leere zeigen. Mit eigenem Namen je Wurzel kann das nicht
    /// passieren, und beim Zurueckschalten ist der alte Stand sofort wieder da.
    ///
    /// Der Name enthaelt den Pfad nicht im Klartext, sondern als kurzen
    /// Pruefwert — ein Dateiname darf keine Schraegstriche enthalten, und der
    /// Ablageort des Nutzers gehoert nicht in einen Dateinamen.
    public static func indexFileName(forRoot root: URL) -> String {
        let key = LibraryPath.normalizedComponents(root).joined(separator: "/")
        let digest = MD5.hexString(of: Data(key.utf8)).prefix(16)
        return "library-index-\(digest).json"
    }

    /// Format des gespeicherten Index. Passt sie nicht, wird der Index verworfen.
    public static let indexFormatVersion = 1

    /// Wurzel der Bibliothek. Absolute URL — gilt nur fuer diesen Programmlauf.
    public let root: URL

    /// Ort fuer Index und Caches (nicht nutzersichtbar).
    public let supportDirectory: URL

    public let fileManager: FileManager

    /// Ordner DIREKT unter der Wurzel, die nicht zur Bibliothek gehoeren.
    ///
    /// Auf iOS ist das `Inbox`: Dorthin legt das System Kopien von AirDrop und
    /// "Oeffnen mit" ab, und weil die Wurzel dort `Documents` IST, tauchte diese
    /// Zwischenablage sonst als eigener Bibliotheksordner auf — samt Dateien,
    /// deren Import gerade fehlgeschlagen ist oder noch laeuft.
    public let excludedFolderNames: Set<String>

    /// Dateiname des Index in `supportDirectory` — siehe `indexFileName(forRoot:)`.
    public let indexFileName: String

    private let lock = NSLock()
    // Serialisiert komplette `refresh()`-Durchlaeufe (Scan + Zuweisung +
    // Speichern) gegeneinander. Der feingranulare `lock` schuetzt nur den
    // Indexzugriff; ohne diese zweite Sperre koennte ein frueher gestarteter,
    // aber spaeter fertig werdender Scan (App-Reload und Importer rufen
    // `refresh()` aus verschiedenen Hintergrund-Tasks) einen neueren Index
    // samt frisch importierter Dateien wieder ueberschreiben.
    private let refreshLock = NSLock()
    private var storedIndex: MusicLibraryIndex

    /// - Parameters:
    ///   - root: Wurzelordner der Musikbibliothek.
    ///   - supportDirectory: Ort fuer Index und Caches.
    ///   - fileManager: fuer Tests austauschbar.
    ///   - excludedFolderNames: Ordner direkt unter der Wurzel, die der Scan
    ///     auslaesst (siehe `excludedFolderNames`). Vorgabe: keine.
    ///   - indexFileName: Dateiname des Index. Vorgabe ist der gemeinsame Name;
    ///     wer die Wurzel wechseln kann, uebergibt `indexFileName(forRoot:)`.
    ///
    /// Legt beide Verzeichnisse bei Bedarf an und laedt einen vorhandenen Index.
    public init(
        root: URL,
        supportDirectory: URL,
        fileManager: FileManager = .default,
        excludedFolderNames: Set<String> = [],
        indexFileName: String = MusicLibrary.defaultIndexFileName
    ) {
        self.root = root.standardizedFileURL
        self.supportDirectory = supportDirectory.standardizedFileURL
        self.fileManager = fileManager
        self.excludedFolderNames = excludedFolderNames
        self.indexFileName = indexFileName
        self.storedIndex = MusicLibraryIndex()
        ensureDirectories()
        loadIndex()
    }

    /// Die Bibliothek an ihrem echten Ort (iOS: `Documents/`, macOS:
    /// `~/Music/Vicious SID Player`). `nil`, wenn das System die Ordner nicht
    /// herausrueckt — dann ist etwas grundlegend kaputt und der Aufrufer muss
    /// eine Fehlermeldung zeigen, statt zu raten.
    public static func standard(fm: FileManager = .default) -> MusicLibrary? {
        guard let root = MusicLibraryLocation.root(fm: fm),
            let support = MusicLibraryLocation.support(fm: fm)
        else {
            return nil
        }
        return MusicLibrary(
            root: root,
            supportDirectory: support,
            fileManager: fm,
            excludedFolderNames: MusicLibraryLocation.excludedFolderNames)
    }

    /// Ablageort des Index.
    public var indexFileURL: URL {
        supportDirectory.appendingPathComponent(indexFileName)
    }

    // MARK: - Zugriff auf den Index

    /// Alle Eintraege, nach relativem Pfad sortiert.
    public var entries: [MusicLibraryEntry] {
        lock.lock()
        defer { lock.unlock() }
        return storedIndex.entries
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedIndex.entries.count
    }

    public var isEmpty: Bool { count == 0 }

    /// Eintrag ueber seine stabile ID (den relativen Pfad).
    public func entry(withRelativePath path: String) -> MusicLibraryEntry? {
        lock.lock()
        defer { lock.unlock() }
        return storedIndex.entries.first { $0.relativePath == path }
    }

    /// Absolute URL eines Eintrags — erst zur Laufzeit gebildet.
    public func url(for entry: MusicLibraryEntry) -> URL {
        entry.url(relativeTo: root)
    }

    /// Absolute URL zu einem relativen Pfad.
    public func url(forRelativePath path: String) -> URL {
        var url = root
        for component in path.split(separator: "/") {
            url.appendPathComponent(String(component))
        }
        return url
    }

    /// Pfad eines beliebigen Ortes relativ zur Bibliothekswurzel — also genau
    /// die stabile ID, unter der er in der Bibliothek stuende. `nil`, wenn die
    /// URL gar nicht unterhalb der Wurzel liegt (die Wurzel selbst zaehlt nicht).
    ///
    /// Damit erkennt der Aufrufer, ob eine von aussen hereingereichte Datei
    /// bereits IN der Bibliothek liegt und deshalb nicht noch einmal kopiert
    /// werden darf.
    public func relativePath(for url: URL) -> String? {
        LibraryPath.relativePath(of: url, underRootComponents: LibraryPath.normalizedComponents(root))
    }

    /// Leert den Index im Speicher. Die Index-DATEI wird davon nicht angefasst
    /// (das macht `LibraryReset`, der dabei die Pfadpruefung anwendet).
    public func clearIndex() {
        lock.lock()
        storedIndex = MusicLibraryIndex()
        lock.unlock()
    }

    // MARK: - Metadaten bei Bedarf

    /// Titel, Komponist und Subtune-Anzahl einer einzelnen Datei.
    ///
    /// Wird ABSICHTLICH nicht beim Scan gemacht: dafuer muss die Datei gelesen
    /// und der PSID-Header geparst werden. Einmal pro angezeigter Zeile ist das
    /// billig, einmal pro Datei beim Start waere es eine halbe Ewigkeit.
    public func metadata(for entry: MusicLibraryEntry) throws -> SidMetadata {
        let data = try Data(contentsOf: url(for: entry))
        return try SidParser.parse(data: data).metadata
    }

    /// Wie oben, aber ueber den relativen Pfad.
    public func metadata(forRelativePath path: String) throws -> SidMetadata {
        let data = try Data(contentsOf: url(forRelativePath: path))
        return try SidParser.parse(data: data).metadata
    }

    // MARK: - Scannen und Abgleichen

    /// Reine Dateisystem-Sicht: was liegt gerade unterhalb der Wurzel?
    /// Der Index wird dabei NICHT veraendert.
    ///
    /// Rekursiv ueber `FileManager.enumerator` mit `.skipsHiddenFiles` (versteckte
    /// Ordner werden gar nicht erst betreten), gefiltert ueber `SidFileType`.
    /// Reagiert auf Task-Abbruch, weil ein Scan ueber eine grosse Sammlung
    /// mehrere Sekunden dauern kann.
    ///
    /// - Throws: `MusicLibraryError.scanFailed`, wenn die Enumeration nicht
    ///   startet oder unterwegs an einem Ordner scheitert (Rechte, File Provider
    ///   kurz weg). Ein solcher Fehler darf NICHT wie eine leere Bibliothek
    ///   aussehen — siehe `MusicLibraryError`. Einzige Ausnahme ist eine
    ///   nachweislich fehlende Wurzel: die zaehlt als leer, denn der Nutzer darf
    ///   ueber die Dateifreigabe alles loeschen.
    public func scan() throws -> [MusicLibraryEntry] {
        try MusicLibrary.scanFolder(
            root,
            fileManager: fileManager,
            excludedFolderNames: excludedFolderNames)
    }

    /// Derselbe Scan fuer einen beliebigen Ordner, ohne Bibliothek und ohne
    /// Index. Die Mac-App braucht das fuer per Drag & Drop hereingezogene
    /// Ordner: die liegen irgendwo auf der Platte, sollen aber nach denselben
    /// Regeln durchsucht werden wie die Bibliothek selbst — vorher standen dafuer
    /// zwei weitere, leicht abweichende Fassungen dieser Schleife in `MainView`.
    ///
    /// Die relativen Pfade der Ergebnisse beziehen sich auf den uebergebenen
    /// Ordner; die absolute URL liefert `MusicLibraryEntry.url(relativeTo:)`.
    public static func scanFolder(
        _ root: URL,
        fileManager: FileManager = .default,
        excludedFolderNames: Set<String> = []
    ) throws -> [MusicLibraryEntry] {
        let result = try scanFolderAllowingPartialResults(
            root, fileManager: fileManager, excludedFolderNames: excludedFolderNames)
        // Alles-oder-nichts: Fuer den Bibliotheksabgleich darf ein halbes
        // Ergebnis den Index nicht ersetzen.
        if let failure = result.traversalError {
            throw MusicLibraryError.scanFailed(failure.message)
        }
        return result.entries
    }

    /// Ergebnis eines Ordner-Scans, der ein Teilergebnis zulaesst.
    public struct FolderScanResult: Sendable {
        /// Alle gefundenen und lesbaren SID-Dateien.
        public let entries: [MusicLibraryEntry]
        /// Der Ast, an dem die Traversierung scheiterte — `nil`, wenn alles
        /// lesbar war. `path` ist der konkrete Pfad, `message` der Systemtext.
        public let traversalError: (path: String, message: String)?
    }

    /// Derselbe Scan, aber mit Teilergebnis UND Fehler getrennt.
    ///
    /// Der Bibliotheksabgleich braucht Alles-oder-nichts; ein per Drag & Drop
    /// hereingezogener fremder Ordner nicht. Dort liess ein einziger unlesbarer
    /// Unterordner vorher auch alle bereits gefundenen, lesbaren SID-Dateien
    /// verschwinden, und die App meldete „Keine .sid Dateien gefunden"
    ///
    public static func scanFolderAllowingPartialResults(
        _ root: URL,
        fileManager: FileManager = .default,
        excludedFolderNames: Set<String> = []
    ) throws -> FolderScanResult {
        #if os(Windows)
            return try scanWindows(root, excluded: excludedFolderNames)
        #else
            let keys: [URLResourceKey] = [
                .isRegularFileKey, .isDirectoryKey,
                .fileSizeKey, .contentModificationDateKey,
            ]
            let rootComponents = LibraryPath.normalizedComponents(root)

            // Der Fehler-Block wird vom Enumerator synchron waehrend der Schleife
            // gerufen. Er merkt sich den ERSTEN Fehler und laeuft weiter, damit ein
            // Teilergebnis wirklich alle lesbaren Dateien enthaelt; ob daraus ein
            // Fehlschlag wird, entscheidet der Aufrufer.
            var traversalError: (path: String, message: String)?
            /// Liegt dieser relative Pfad in einem ausgeschlossenen Ast?
            func isExcluded(_ relative: String?) -> Bool {
                guard !excludedFolderNames.isEmpty, let relative,
                    let top = relative.split(separator: "/").first
                else { return false }
                return excludedFolderNames.contains(String(top))
            }
            guard
                let enumerator = fileManager.enumerator(
                    at: root,
                    includingPropertiesForKeys: keys,
                    options: [.skipsHiddenFiles],
                    errorHandler: { url, error in
                        // Nur die Wurzel selbst liegt nicht UNTERHALB der Wurzel — so
                        // erkennt man, ob der Fehler die Wurzel oder einen Ast betrifft.
                        let relative = LibraryPath.relativePath(of: url, underRootComponents: rootComponents)
                        let isRoot = relative == nil
                        // Ein Fehler aus einem ausdruecklich AUSGESCHLOSSENEN Ast (auf
                        // iOS `Documents/Inbox`) geht die Bibliothek nichts an; er darf
                        // den ganzen Abgleich nicht scheitern lassen
                        //
                        if isExcluded(relative) { return true }
                        let nsError = error as NSError
                        let missing =
                            nsError.domain == NSCocoaErrorDomain
                            && nsError.code == NSFileReadNoSuchFileError
                        if !(isRoot && missing), traversalError == nil {
                            traversalError = (url.path, error.localizedDescription)
                        }
                        // WEITERLAUFEN statt abbrechen. Der Abbruch machte das
                        // Ergebnis von der alphabetischen Reihenfolge abhaengig: Lag
                        // der unlesbare Ast vorn, fehlten auch alle danach liegenden
                        // lesbaren Dateien. Der strenge `scanFolder` wirft trotzdem —
                        // er wertet `traversalError` aus.
                        return true
                    }
                )
            else {
                throw MusicLibraryError.scanFailed(
                    String(
                        format: CoreLocalization.string("Der Ordner „%@“ konnte nicht geöffnet werden."),
                        root.lastPathComponent))
            }

            var result: [MusicLibraryEntry] = []
            var seen = 0

            for case let url as URL in enumerator {
                seen += 1
                // Nicht bei jeder Datei den Task-Status abfragen — alle 256 Eintraege
                // reicht voellig und kostet nichts.
                if seen.isMultiple(of: 256) { try Task.checkCancellation() }

                let values = try? url.resourceValues(forKeys: Set(keys))
                let relativeOrNil = LibraryPath.relativePath(of: url, underRootComponents: rootComponents)
                // Ausgeschlossene Aeste (auf iOS `Documents/Inbox`) gehoeren nicht in
                // die Bibliothek. Der Vergleich laeuft ueber die ERSTE Komponente des
                // relativen Pfades, damit ein gleichnamiger Unterordner tiefer im
                // Baum davon unberuehrt bleibt.
                //
                // Der ausgeschlossene Ast wird jetzt beim VERZEICHNISEINTRAG
                // uebersprungen. Vorher lief der Enumerator trotzdem hinein, und ein
                // unlesbarer Unterordner darin liess den ganzen Abgleich scheitern
                //
                if isExcluded(relativeOrNil) {
                    if values?.isDirectory == true { enumerator.skipDescendants() }
                    continue
                }
                guard SidFileType.matches(url) else { continue }
                guard values?.isRegularFile == true else { continue }
                guard let relative = relativeOrNil else { continue }

                result.append(
                    MusicLibraryEntry(
                        relativePath: relative,
                        displayName: url.deletingPathExtension().lastPathComponent,
                        fileSize: values?.fileSize ?? 0,
                        // Ohne Datum (z.B. auf exotischen Dateisystemen) nehmen wir den
                        // Beginn der Unix-Zeitrechnung: definiert und vergleichbar.
                        modificationDate: values?.contentModificationDate ?? Date(timeIntervalSince1970: 0)
                    ))
            }

            // Vor dem Ergebnis: ein abgebrochener Task soll seinen
            // `CancellationError` behalten.
            try Task.checkCancellation()
            // Stabile, plattformunabhaengige Ordnung. Eine "natuerliche" Sortierung
            // (Track2 vor Track10) waere huebscher, ist aber sprachabhaengig und
            // damit nicht reproduzierbar — das darf die UI selbst machen.
            result.sort { $0.relativePath < $1.relativePath }
            return FolderScanResult(entries: result, traversalError: traversalError)
        #endif
    }

    /// Gleicht den Index gegen das Dateisystem ab ("reconcile"), speichert ihn
    /// und meldet, was dazukam, verschwand oder sich geaendert hat.
    ///
    /// Das ist die Pflichtuebung fuer Import-Weg B (Finder-Dateifreigabe): dort
    /// legt der Nutzer Dateien ab, ohne dass die App etwas davon mitbekommt.
    @discardableResult
    public func refresh() throws -> MusicLibraryChanges {
        // Ein Refresh ist erst mit dem Speichern fertig — Scan, Zuweisung und
        // `saveIndex()` laufen deshalb als EINE exklusive Operation. Sonst
        // koennte ein langsamer alter Scan das Ergebnis eines neueren
        // ueberschreiben (Details am `refreshLock` oben).
        refreshLock.lock()
        defer { refreshLock.unlock() }

        let scanned = try scan()

        lock.lock()
        let previous = storedIndex.entries
        storedIndex = MusicLibraryIndex(entries: scanned)
        lock.unlock()

        try saveIndex()
        return MusicLibrary.changes(from: previous, to: scanned)
    }

    /// Vergleicht zwei Eintragslisten. Getrennt und pur, damit die Logik ohne
    /// Dateisystem testbar bleibt.
    public static func changes(
        from previous: [MusicLibraryEntry],
        to current: [MusicLibraryEntry]
    ) -> MusicLibraryChanges {
        var previousByPath: [String: MusicLibraryEntry] = [:]
        previousByPath.reserveCapacity(previous.count)
        for entry in previous { previousByPath[entry.relativePath] = entry }

        var added: [MusicLibraryEntry] = []
        var modified: [MusicLibraryEntry] = []

        for entry in current {
            guard let old = previousByPath.removeValue(forKey: entry.relativePath) else {
                added.append(entry)
                continue
            }
            if !isUnchanged(old, entry) { modified.append(entry) }
        }

        // Was jetzt noch in der Zuordnung uebrig ist, stand im Index, liegt aber
        // nicht mehr auf Platte — also von aussen geloescht.
        let removed = previousByPath.values.sorted { $0.relativePath < $1.relativePath }
        return MusicLibraryChanges(added: added, removed: removed, modified: modified)
    }

    /// Gleiche Groesse und (bis auf eine Millisekunde) gleiches Datum = unveraendert.
    /// Die Toleranz faengt Rundungsunterschiede ab, die beim JSON-Umweg oder
    /// zwischen Dateisystemen mit unterschiedlicher Zeitaufloesung entstehen.
    private static func isUnchanged(_ lhs: MusicLibraryEntry, _ rhs: MusicLibraryEntry) -> Bool {
        guard lhs.fileSize == rhs.fileSize else { return false }
        let delta = abs(lhs.modificationDate.timeIntervalSince1970 - rhs.modificationDate.timeIntervalSince1970)
        return delta <= 0.001
    }

    // MARK: - Ordnerbaum

    /// Baut den Ordnerbaum aus den aktuellen Eintraegen. Ordner ohne SID-Dateien
    /// tauchen nicht auf — sie waeren in der Bibliotheksansicht nur leere Zweige.
    public func folderTree() -> MusicLibraryFolder {
        MusicLibrary.folderTree(for: entries)
    }

    /// Reine Funktion, damit sie ohne Dateisystem testbar ist.
    public static func folderTree(for entries: [MusicLibraryEntry]) -> MusicLibraryFolder {
        makeFolder(path: "", name: "", entries: entries, depth: 0)
    }

    /// Gruppiert die Eintraege rekursiv nach ihrer `depth`-ten Pfadkomponente.
    /// Beispiel bei depth 0 und "Tel_Jeroen/Cybernoid.sid": Schluessel
    /// "Tel_Jeroen". Eintraege, deren Pfad genau `depth + 1` Komponenten hat,
    /// liegen direkt in diesem Ordner.
    private static func makeFolder(
        path: String,
        name: String,
        entries: [MusicLibraryEntry],
        depth: Int
    ) -> MusicLibraryFolder {
        var direct: [MusicLibraryEntry] = []
        var buckets: [String: [MusicLibraryEntry]] = [:]

        for entry in entries {
            let components = entry.pathComponents
            if components.count == depth + 1 {
                direct.append(entry)
            } else if components.count > depth + 1 {
                buckets[components[depth], default: []].append(entry)
            }
        }

        let subfolders = buckets.keys.sorted().map { key in
            makeFolder(
                path: path.isEmpty ? key : path + "/" + key,
                name: key,
                entries: buckets[key] ?? [],
                depth: depth + 1)
        }

        return MusicLibraryFolder(
            path: path,
            name: name,
            subfolders: subfolders,
            entries: direct.sorted { $0.fileName < $1.fileName }
        )
    }

    // MARK: - Laden und Speichern

    /// Laedt den Index von Platte. Fehlende oder kaputte Datei ist KEIN Fehler:
    /// dann startet die Bibliothek leer und der naechste `refresh()` baut sie neu
    /// auf. Ein Absturz waere hier die schlechteste aller Reaktionen — der Index
    /// ist Wegwerf-Information, die Musik liegt weiter im Ordner.
    public func loadIndex() {
        let decoded: MusicLibraryIndex?
        if let data = try? Data(contentsOf: indexFileURL),
            let parsed = try? JSONDecoder().decode(MusicLibraryIndex.self, from: data),
            parsed.formatVersion == MusicLibrary.indexFormatVersion
        {
            decoded = parsed
        } else {
            decoded = nil
        }

        lock.lock()
        storedIndex = decoded ?? MusicLibraryIndex()
        lock.unlock()
    }

    /// Schreibt den Index atomar (erst temporaer, dann umbenennen) — ein
    /// Absturz mitten im Schreiben hinterlaesst so keine halbe Datei.
    public func saveIndex() throws {
        lock.lock()
        let snapshot = storedIndex
        lock.unlock()

        ensureDirectories()
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: indexFileURL, options: .atomic)
    }

    /// Legt Wurzel und Support-Ordner an, falls sie fehlen. Absichtlich ohne
    /// Fehlerweitergabe: schlaegt es fehl, scheitert der naechste echte Zugriff
    /// mit einer aussagekraeftigeren Meldung.
    private func ensureDirectories() {
        try? LibraryDirectory.ensure(root, fm: fileManager)
        try? LibraryDirectory.ensure(supportDirectory, fm: fileManager)
    }
}

// Verzeichnis anlegen, falls es fehlt — fuer Bibliothek, Importer, Reset und
// Ortsbestimmung.
//
// Warum das nicht einfach `createDirectory(withIntermediateDirectories: true)`
// ist: Auf manchen Dateisystemen scheitert der Aufruf auch dann, wenn das
// Verzeichnis bereits existiert. Wer den Fehler ungeprueft weiterreicht, meldet
// also ein Problem, wo keins ist. Deshalb wird im Fehlerfall nachgesehen, ob das
// Ziel inzwischen (oder schon vorher) als Verzeichnis dasteht.
//
// Diese Nachpruefung stand vorher an vier Stellen in leicht verschiedenen
// Fassungen. Hier steht sie einmal; die Aufrufer unterscheiden sich nur noch
// darin, WAS sie im Fehlerfall melden.
enum LibraryDirectory {
    /// - Throws: den urspruenglichen Dateisystemfehler, wenn danach immer noch
    ///   kein Verzeichnis da ist (etwa weil an der Stelle eine Datei liegt).
    ///   Aufrufer mit eigenem Fehlertyp fangen ihn und uebersetzen.
    static func ensure(_ url: URL, fm: FileManager) throws {
        do {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            var isDirectory: ObjCBool = false
            let exists = fm.fileExists(atPath: url.path, isDirectory: &isDirectory)
            if !(exists && isDirectory.boolValue) { throw error }
        }
    }
}

// Gemeinsame Pfad-Arithmetik fuer Bibliothek, Importer und Reset.
//
// Warum nicht einfach `url.path.hasPrefix(root.path)`? Weil dabei zu viel
// schiefgeht: "/tmp/lib2" faengt mit "/tmp/lib" an, ist aber ein ganz anderer
// Ordner; "../" im Pfad wuerde stillschweigend nach oben zeigen; und auf macOS
// ist `/tmp` ein Symlink auf `/private/tmp`, weshalb derselbe Ordner zwei
// verschiedene Schreibweisen hat. Deshalb wird immer normalisiert und dann
// KOMPONENTENWEISE verglichen.
enum LibraryPath {

    /// Pfadbestandteile in normalisierter Form: ".." aufgeloest, Symlinks
    /// aufgeloest. Beide Seiten eines Vergleichs muessen hier durch.
    static func normalizedComponents(_ url: URL) -> [String] {
        var ancestor = url.standardizedFileURL
        var missing: [String] = []
        // Foundation loest Symlinks bei einem noch nicht vorhandenen Blatt
        // nicht durchgaengig auf. Daher den vorhandenen Vorfahren kanonisieren.
        while !FileManager.default.fileExists(atPath: ancestor.path) {
            let parent = ancestor.deletingLastPathComponent()
            guard parent.path != ancestor.path else { break }
            missing.insert(ancestor.lastPathComponent, at: 0)
            ancestor = parent
        }
        var components = ancestor.resolvingSymlinksInPath().pathComponents + missing
        // Sonderfall macOS: `/var`, `/tmp` und `/etc` sind Symlinks nach
        // `/private/…`. Foundation entfernt das "/private" beim Aufloesen nur
        // dann, wenn der Pfad tatsaechlich existiert — ein noch nicht angelegtes
        // Ziel saehe sonst anders aus als sein bereits vorhandener Elternordner,
        // und der Vergleich schluege fehl. Deshalb hier IMMER entfernen.
        // Diese Komponenten dienen ausschliesslich dem Vergleich; es wird nie
        // eine Datei ueber sie geoeffnet.
        if components.count >= 2, components[0] == "/", components[1] == "private" {
            components.remove(at: 1)
        }
        return components
    }

    /// Pfad von `url` relativ zur Wurzel, oder `nil`, wenn `url` gar nicht
    /// unterhalb der Wurzel liegt (die Wurzel selbst zaehlt nicht als "unterhalb").
    static func relativePath(of url: URL, underRootComponents rootComponents: [String]) -> String? {
        let components = normalizedComponents(url)
        guard components.count > rootComponents.count else { return nil }
        guard Array(components.prefix(rootComponents.count)) == rootComponents else { return nil }
        return components.dropFirst(rootComponents.count).joined(separator: "/")
    }

    /// Liegt `url` echt unterhalb von `root`?
    static func isContained(_ url: URL, in root: URL) -> Bool {
        relativePath(of: url, underRootComponents: normalizedComponents(root)) != nil
    }
}
