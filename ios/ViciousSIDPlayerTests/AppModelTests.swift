import XCTest
import Combine
import ViciousSIDPlayerCore
@testable import ViciousSIDPlayer

// Tests der iOS-Glue-Schicht.
//
// Abgrenzung zu `swift test`: dort liegen Parser, Emulation und die
// plattformneutrale Bibliothekslogik. Hier steht nur das, was es ohne iOS gar
// nicht gibt — das App-Modell, seine Filterlogik und der Vertrag der
// Info.plist. Beide Suiten muessen gruen sein; die eine ersetzt die andere nicht.
//
// Keine echten `.sid`-Dateien: alle Fixtures entstehen zur Laufzeit im
// temporaeren Verzeichnis.
final class AppModelTests: XCTestCase {

    /// Eigene, vor und nach jedem Test geleerte UserDefaults-Suite.
    /// Vorher schrieben die Tests in
    /// `UserDefaults.standard` der Test-App und raeumten nicht auf: Favoriten,
    /// `shuffle` und die Sitzungsschluessel blieben liegen, die Tests hingen
    /// damit von ihrer Reihenfolge ab und veraenderten den Simulatorzustand
    /// ueber den einzelnen Test hinaus (Review-Fund 2026-08-17).
    // Ein stabiler Name verhindert eine neue zurückbleibende plist je Test.
    private let suiteName = "vsp-tests-app-model"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    /// Ein Modell auf der Testsuite — nie auf dem produktiven Speicher.
    @MainActor
    private func makeModel() -> AppModel { AppModel(defaults: defaults, listeningFileURL: nil) }

    @MainActor
    func testMissingDatabaseStatusesAndImportErrorUseTheAppLanguage() {
        let model = makeModel()
        model.handleIncomingFile(at: URL(fileURLWithPath: "/Unknown.txt"))
        if CoreLocalization.languageCode == "de" {
            XCTAssertEqual(AppModel.missingSonglengthsStatus, "Keine Songlängen-Datenbank importiert")
            XCTAssertEqual(AppModel.missingSTILStatus, "Keine STIL-Datei importiert")
            XCTAssertEqual(model.errorMessage, "Unknown.txt ist keine SID-Datei.")
        } else {
            XCTAssertEqual(AppModel.missingSonglengthsStatus, "No tune-length database imported")
            XCTAssertEqual(AppModel.missingSTILStatus, "No STIL file imported")
            XCTAssertEqual(model.errorMessage, "Unknown.txt is not a SID file.")
        }
    }

    // MARK: - Titel-Anmerkungen (STIL)

    // Die Bruecke zwischen Titel-ID und Datenbank. Der Parser selbst steht im
    // Core und ist dort getestet; hier zaehlt, dass die App die richtige Zeile
    // findet — auf iOS ueber ein eindeutiges Pfadende, weil die Bibliothek
    // immer in `Documents/` liegt und nie die HVSC-Ordnerstruktur hat.
    @MainActor
    private func modelWithSTIL() -> AppModel {
        let model = makeModel()
        model.stilDB = STILDatabase.parse(
            text: [
                "/MUSICIANS/H/Hubbard_Rob/",
                "COMMENT: Anmerkung zum ganzen Ordner.",
                "",
                "/MUSICIANS/H/Hubbard_Rob/Commando.sid",
                "COMMENT: Anmerkung zur Datei.",
                "(#2)",
                "  NAME: Highscore",
            ].joined(separator: "\n"))
        return model
    }

    @MainActor
    func testSTILInfoIsFoundForAFlatlyImportedTrack() {
        let model = modelWithSTIL()
        model.setCurrentTrackID("Commando.sid")

        let info = model.currentSTILInfo
        XCTAssertNotNil(info, "Der eindeutige Dateiname genuegt fuer die Zuordnung")
        XCTAssertEqual(info?.file.first?.value, "Anmerkung zur Datei.")
        XCTAssertEqual(info?.folder.first?.value, "Anmerkung zum ganzen Ordner.")
    }

    @MainActor
    func testSTILInfoIsEmptyWithoutADatabase() {
        let model = makeModel()
        model.setCurrentTrackID("Commando.sid")
        XCTAssertNil(model.currentSTILInfo)
    }

    @MainActor
    func testSTILInfoIsEmptyForAnUnknownTrack() {
        let model = modelWithSTIL()
        model.setCurrentTrackID("Irgendwas/Unbekannt.sid")
        XCTAssertNil(model.currentSTILInfo)
    }

    @MainActor
    func testSTILInfoIsEmptyWhileNoTrackIsSelected() {
        let model = modelWithSTIL()
        model.setCurrentTrackID(nil)
        XCTAssertNil(model.currentSTILInfo)
    }

    @MainActor
    func testLengthAndSubtuneChangesNotifyViewsObservingOnlyTheModel() {
        let model = makeModel()
        var changes = 0
        let subscription = model.objectWillChange.sink { changes += 1 }
        model.currentTrackLengths = [60, 180]
        XCTAssertGreaterThan(changes, 0)
        changes = 0
        model.computedLength = 120
        XCTAssertGreaterThan(changes, 0)
        changes = 0
        model.coordinator.subtunesCount = 2
        model.setSubtune(1)
        XCTAssertGreaterThan(changes, 0)
        XCTAssertEqual(model.currentDuration, 180)
        withExtendedLifetime(subscription) {}
    }

    // MARK: - Zeitformatierung

    func testFormatTime() {
        XCTAssertEqual(AppModel.formatTime(0), "0:00")
        XCTAssertEqual(AppModel.formatTime(9), "0:09")
        XCTAssertEqual(AppModel.formatTime(65), "1:05")
        XCTAssertEqual(AppModel.formatTime(600), "10:00")
        XCTAssertEqual(AppModel.formatTime(3661), "1:01:01")
    }

    // Der Scrubber liefert beim Ziehen gelegentlich NaN oder negative Werte.
    // Die duerfen nicht als "nan:aN" in der Oberflaeche landen.
    func testFormatTimeRejectsInvalidValues() {
        XCTAssertEqual(AppModel.formatTime(.nan), "0:00")
        XCTAssertEqual(AppModel.formatTime(.infinity), "0:00")
        XCTAssertEqual(AppModel.formatTime(-42), "0:00")
    }

    // Der Ordnerbaum selbst steht seit 2026-08-23 im Core und wird dort
    // geprueft: die rekursive Titelzahl in `LibraryTests`
    // (testFolderTreeCountsEntriesRecursively), das Flachklopfen der sichtbaren
    // Zeilen in `LibraryOutlineTests`. Die iOS-Fassung ist nur noch die
    // Uebersetzung in die Zeilentypen dieser Ansicht.

    // MARK: - Fortschritt

    func testImportProgressFraction() {
        // Solange die Gesamtzahl noch gezaehlt wird, gibt es keinen Bruchteil —
        // die UI zeigt dann einen unbestimmten Fortschritt statt "0 %".
        XCTAssertNil(ImportProgress(current: 0, total: 0, currentFile: "").fraction)
        XCTAssertEqual(ImportProgress(current: 1, total: 4, currentFile: "").fraction, 0.25)
        // Mehr Dateien als erwartet darf nicht ueber 100 % hinauslaufen.
        XCTAssertEqual(ImportProgress(current: 9, total: 4, currentFile: "").fraction, 1.0)
    }

    // MARK: - Dateityp

    func testSidFileTypeIsCaseInsensitive() {
        // Sammlungen aus dem Netz mischen ".sid" und ".SID".
        XCTAssertTrue(SidFileType.matches(URL(fileURLWithPath: "/tmp/a.sid")))
        XCTAssertTrue(SidFileType.matches(URL(fileURLWithPath: "/tmp/a.SID")))
        XCTAssertFalse(SidFileType.matches(URL(fileURLWithPath: "/tmp/a.mp3")))
        XCTAssertFalse(SidFileType.matches(URL(fileURLWithPath: "/tmp/sid")))
    }

    // MARK: - Bibliothekswurzel

    // Auf iOS muss die Wurzel im Documents-Ordner liegen: nur der ist ueber die
    // Finder-Dateifreigabe und die Dateien-App von aussen erreichbar. Liegt sie
    // woanders, ist Import-Weg B still kaputt.
    func testLibraryRootIsInsideDocuments() throws {
        let root = try XCTUnwrap(MusicLibraryLocation.root())
        let documents = try XCTUnwrap(
            FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        )
        XCTAssertEqual(root.standardizedFileURL.path, documents.standardizedFileURL.path)
    }

    // Index und Caches gehoeren NICHT in den Documents-Ordner — sonst sieht der
    // Nutzer sie in der Dateifreigabe zwischen seiner Musik liegen und loescht sie.
    func testSupportDirectoryIsNotVisibleToTheUser() throws {
        let support = try XCTUnwrap(MusicLibraryLocation.support())
        let documents = try XCTUnwrap(
            FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        )
        XCTAssertFalse(support.standardizedFileURL.path.hasPrefix(documents.standardizedFileURL.path))
    }

    // MARK: - Szenenphase

    // Der Vertrag lautet: im Hintergrund steht die Visualisierung still, das
    // Audio laeuft weiter. Was hier geprueft werden kann, ist die Weiche —
    // `isSceneActive`, an dem der Zeichen-Timer haengt. Dass die Musik dabei
    // wirklich weiterspielt, ist nur auf echter Hardware belegbar (siehe
    // ios/GERAETETEST.md); der Simulator suspendiert anders.
    @MainActor
    func testScenePhaseTogglesVisualisationButNeverStopsPlayback() {
        let model = makeModel()
        XCTAssertTrue(model.isSceneActive)

        model.scenePhaseChanged(to: .background)
        XCTAssertFalse(model.isSceneActive, "Im Hintergrund darf nicht gezeichnet werden.")
        XCTAssertFalse(
            model.coordinator.isPaused,
            "Der Wechsel in den Hintergrund darf die Wiedergabe NICHT pausieren.")

        model.scenePhaseChanged(to: .active)
        XCTAssertTrue(model.isSceneActive)
    }

    // MARK: - Songlaenge: die Reihenfolge ist ein Architekturvertrag

    // Die Dauer eines Titels entscheidet ueber Scrubber, Auto-Next,
    // Sperrbildschirm und WAV-Export. Sie wird in einer festen Reihenfolge
    // aufgeloest: HVSC-Datenbank, dann berechneter Cache, sonst das Fallback.
    // Diese Reihenfolge steht in den Projektregeln — bisher hielt sie kein Test
    // fest, obwohl sie sich mit einer einzigen umgestellten Zeile kippen liesse.
    @MainActor
    func testCurrentDurationFollowsTheDocumentedOrder() {
        let model = makeModel()

        // 1. Nichts bekannt -> Fallback.
        model.currentTrackLengths = nil
        model.computedLength = nil
        XCTAssertEqual(
            model.currentDuration, AppModel.fallbackDurationSeconds,
            "Ohne jede Quelle muss das Fallback gelten")

        // 2. Nur eine berechnete Laenge -> die gewinnt gegen das Fallback.
        model.computedLength = 42
        XCTAssertEqual(model.currentDuration, 42)

        // 3. Die HVSC-Datenbank gewinnt gegen die berechnete Laenge.
        model.currentTrackLengths = [111, 222]
        XCTAssertEqual(
            model.currentDuration, 111,
            "Der kuratierte Datenbankwert hat immer Vorrang")

        // 4. Kennt die Datenbank den laufenden Subtune nicht, faellt es auf die
        //    berechnete Laenge zurueck — nicht auf einen fremden Subtune.
        model.currentTrackLengths = []
        XCTAssertEqual(model.currentDuration, 42)
    }

    // MARK: - Sichtbare Liste

    // `visibleTracks` ist mehr als eine Anzeige: es ist zugleich die
    // Reihenfolge, in der „Weiter" und „Zurueck" laufen. Suche und
    // Favoritenfilter duerfen deshalb nicht auseinanderlaufen.
    @MainActor
    func testVisibleTracksAppliesSearchAndFavouritesTogether() {
        let model = makeModel()
        let tracks = [
            LibraryTrack(id: "Hubbard/Commando.sid", name: "Commando", folderPath: "Hubbard"),
            LibraryTrack(id: "Hubbard/Sanxion.sid", name: "Sanxion", folderPath: "Hubbard"),
            LibraryTrack(id: "Galway/Rambo.sid", name: "Rambo", folderPath: "Galway"),
        ]
        model.applyLibrary(tracks: tracks, folderTree: AppModel.emptyFolderTree)
        XCTAssertEqual(model.visibleTracks.count, 3)

        // Suche greift auf Titel UND Ordnernamen.
        model.searchText = "galway"
        XCTAssertEqual(
            model.visibleTracks.map(\.name), ["Rambo"],
            "Die Suche muss auch den Ordnernamen erfassen")
        model.searchText = "SANX"
        XCTAssertEqual(
            model.visibleTracks.map(\.name), ["Sanxion"],
            "Die Suche ist unabhaengig von Gross- und Kleinschreibung")

        // Beide Filter zusammen: nur Favoriten, die auch zur Suche passen.
        model.searchText = "hubbard"
        model.setFavorites(["Hubbard/Sanxion.sid", "Galway/Rambo.sid"])
        model.favoritesOnly = true
        XCTAssertEqual(
            model.visibleTracks.map(\.name), ["Sanxion"],
            "Suche und Favoritenfilter muessen gemeinsam greifen")

        // Leerraum in der Suche darf nicht alles ausfiltern.
        model.searchText = "   "
        XCTAssertEqual(model.visibleTracks.count, 2, "Nur Leerraum ist keine Suche")
    }

    // Verschwindet der laufende Titel von aussen (Dateifreigabe, Loeschen), gilt
    // kein Titel mehr als aktuell — die Wiedergabe laeuft aber weiter, bis der
    // Nutzer etwas anderes waehlt.
    @MainActor
    func testCurrentTrackIsForgottenWhenItDisappearsFromTheLibrary() {
        let model = makeModel()
        let track = LibraryTrack(id: "A/x.sid", name: "x", folderPath: "A")
        model.applyLibrary(tracks: [track], folderTree: AppModel.emptyFolderTree)
        model.setCurrentTrackID("A/x.sid")
        XCTAssertNotNil(model.currentTrack)

        model.applyLibrary(tracks: [], folderTree: AppModel.emptyFolderTree)
        XCTAssertNil(model.currentTrackID, "Ein verschwundener Titel darf nicht aktuell bleiben")
    }

    // MARK: - Favoriten

    // Favoriten haengen an RELATIVEN Pfaden, nicht an absoluten URLs: der
    // App-Container bekommt bei jeder Neuinstallation eine neue UUID.
    @MainActor
    func testFavouritesToggleRoundTrips() {
        let model = makeModel()
        let id = "Hubbard/Commando.sid"
        let previous = model.defaults.stringArray(forKey: AppModel.Keys.favorites)
        defer { model.defaults.set(previous, forKey: AppModel.Keys.favorites) }

        model.setFavorites([])
        XCTAssertFalse(model.isFavorite(id))

        model.toggleFavorite(id)
        XCTAssertTrue(model.isFavorite(id))
        XCTAssertEqual(
            model.defaults.stringArray(forKey: AppModel.Keys.favorites), [id],
            "Der Favorit muss als relativer Pfad gespeichert sein")

        model.toggleFavorite(id)
        XCTAssertFalse(model.isFavorite(id))
    }

    // MARK: - Sitzungswiederherstellung

    // Ist die Wiederherstellung abgeschaltet, darf auch nichts geschrieben
    // werden — sonst taucht der Stand nach dem Wiedereinschalten aus einer
    // Sitzung auf, die der Nutzer laengst vergessen hat.
    @MainActor
    func testSessionStateIsNotWrittenWhileRestoreIsDisabled() {
        let model = makeModel()
        let defaults = model.defaults
        let previousEnabled = defaults.object(forKey: AppModel.Keys.sessionRestore)
        let previousID = defaults.object(forKey: AppModel.Keys.lastTrackID)
        defer {
            defaults.set(previousEnabled, forKey: AppModel.Keys.sessionRestore)
            defaults.set(previousID, forKey: AppModel.Keys.lastTrackID)
        }

        model.clearSessionState()
        model.setCurrentTrackID("A/x.sid")

        model.sessionRestoreEnabled = false
        model.saveSessionState()
        XCTAssertNil(
            defaults.string(forKey: AppModel.Keys.lastTrackID),
            "Bei abgeschalteter Wiederherstellung darf nichts gesichert werden")

        model.sessionRestoreEnabled = true
        model.saveSessionState()
        XCTAssertEqual(defaults.string(forKey: AppModel.Keys.lastTrackID), "A/x.sid")

        model.clearSessionState()
        XCTAssertNil(
            defaults.string(forKey: AppModel.Keys.lastTrackID),
            "clearSessionState muss den Stand wirklich entfernen")
    }

    // Ohne Titel in der Bibliothek passiert nichts — mehr belegt dieser Test
    // nicht, und mehr behauptet er jetzt auch nicht mehr. Der eigentliche
    // Shuffle-Vertrag braucht eine ECHTE, ladbare Bibliothek und steht deshalb
    // in LibraryImportIntegrationTests
    // (testShuffleRestorePreparesARandomTrackInsteadOfTheSavedOne,
    // Review-Fund 2026-08-17).
    @MainActor
    func testRestoreDoesNothingWithoutTracks() {
        let model = makeModel()
        model.applyLibrary(tracks: [], folderTree: AppModel.emptyFolderTree)
        model.shuffle = true
        model.restoreSessionIfPossible()
        XCTAssertNil(model.currentTrackID)

        model.shuffle = false
        model.restoreSessionIfPossible()
        XCTAssertNil(model.currentTrackID)
    }

    // MARK: - Info.plist-Vertrag

    // Diese Schluessel sind keine Kosmetik: ohne sie ist die App im Kern kaputt,
    // und zwar auf eine Art, die man im Simulator nicht bemerkt. Deshalb ein Test.
    func testInfoPlistEnablesBackgroundAudio() throws {
        let modes = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
        )
        XCTAssertTrue(
            modes.contains("audio"),
            "Ohne UIBackgroundModes=audio friert iOS die App beim Sperren ein.")
    }

    func testInfoPlistEnablesFileSharing() throws {
        // Import-Weg B: iPhone am Kabel -> Finder -> Dateien -> ganze Ordner ablegen.
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIFileSharingEnabled") as? Bool, true)
        XCTAssertEqual(
            Bundle.main.object(forInfoDictionaryKey: "LSSupportsOpeningDocumentsInPlace") as? Bool,
            true
        )
    }

    func testInfoPlistDeclaresSidType() throws {
        let declarations = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "UTImportedTypeDeclarations") as? [[String: Any]]
        )
        let sid = try XCTUnwrap(declarations.first { $0["UTTypeIdentifier"] as? String == SidFileType.uti })
        let key = try XCTUnwrap(sid["UTTypeDescription"] as? String)
        let documents = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]])
        let document = documents.first { ($0["LSItemContentTypes"] as? [String])?.contains(SidFileType.uti) == true }
        XCTAssertEqual(document?["CFBundleTypeName"] as? String, key)

        // Der Systemdialog und der plattformunabhängige Core sollen dieselbe Bezeichnung liefern.
        for (language, expected) in ["de": "SID-Musikstück für Commodore 64", "en": "Commodore 64 SID tune"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"))
            let bundle = try XCTUnwrap(Bundle(url: url))
            let description = bundle.localizedString(forKey: key, value: nil, table: "InfoPlist")
            XCTAssertEqual(description, expected)
            if language == CoreLocalization.languageCode {
                XCTAssertEqual(description, SidFileType.localizedDescription)
            }
        }
    }

    // MARK: - Privacy-Manifest

    func testPrivacyManifestDeclaresNoTracking() throws {
        let url = try XCTUnwrap(
            Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
            "PrivacyInfo.xcprivacy fehlt im App-Bundle.")
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((plist["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)
        XCTAssertEqual((plist["NSPrivacyTrackingDomains"] as? [Any])?.count, 0)
    }
}
