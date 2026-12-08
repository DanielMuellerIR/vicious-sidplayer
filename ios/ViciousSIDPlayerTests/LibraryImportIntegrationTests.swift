import XCTest
import ViciousSIDTestSupport
@testable import ViciousSIDPlayerCore
@testable import ViciousSIDPlayer

/// Haelt genau den ersten Dateizugriff offen, bis der Test den zweiten Import
/// gestartet hat. So prueft der Test das Wettrennen ohne Dateigroessen- oder
/// Scheduler-Glueck.
private actor ImportReadBarrier {
    private let blockedURL: URL
    private let reached: XCTestExpectation
    private var wasReleased = false
    private var continuation: CheckedContinuation<Void, Never>?

    init(blockedURL: URL, reached: XCTestExpectation) {
        self.blockedURL = blockedURL.standardizedFileURL
        self.reached = reached
    }

    func load(_ url: URL) async throws -> Data {
        if url.standardizedFileURL == blockedURL {
            reached.fulfill()
            // Der echte Import bricht den ersten Auftrag ab. Die Test-Sperre
            // muss auf diesen Abbruch reagieren, sonst koennte der zweite
            // Auftrag nie hinter dem ersten weiterlaufen.
            await withTaskCancellationHandler {
                await waitUntilReleased()
            } onCancel: {
                Task { await self.release() }
            }
        }
        return try Data(contentsOf: url)
    }

    private func waitUntilReleased() async {
        guard !wasReleased else { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func release() {
        wasReleased = true
        continuation?.resume()
        continuation = nil
    }
}

/// Hält die Zielprüfung des neunten Kopierauftrags im Import-Task an.
private final class ImportDestinationGate: FileManager, @unchecked Sendable {
    private enum State {
        case armed, reached, released
    }

    let reached = XCTestExpectation(description: "Der Import prüft das neunte Kopierziel")
    private let destinationPath: String
    private let lock = NSLock()
    private var state = State.armed
    private let releaseSignal = DispatchSemaphore(value: 0)

    init(destination: URL) {
        destinationPath = destination.path
        super.init()
    }

    override func fileExists(atPath path: String) -> Bool {
        if path == destinationPath, !Thread.isMainThread,
            lock.withLock({
                guard state == .armed else { return false }
                state = .reached
                return true
            })
        {
            reached.fulfill()
            if releaseSignal.wait(timeout: .now() + 30) == .timedOut {
                XCTFail("Der Test hat das Kopierziel nicht freigegeben.")
            }
        }
        return super.fileExists(atPath: path)
    }

    func release() {
        lock.withLock {
            guard state != .released else { return }
            state = .released
            releaseSignal.signal()
        }
    }
}

private actor ResetEstimateBarrier {
    private var released = false
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        guard !released else { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

private actor LibraryScanGate {
    let firstScanComplete = XCTestExpectation(description: "Alter Scan ist fertig, Ergebnis wartet noch")
    private(set) var scanCount = 0
    private var released = false
    private var continuation: CheckedContinuation<Void, Never>?

    func refresh(_ library: MusicLibrary) async throws {
        scanCount += 1
        try library.refresh()
        if scanCount == 1 {
            firstScanComplete.fulfill()
            guard !released else { return }
            await withCheckedContinuation { continuation = $0 }
        }
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

// Der Import-Durchlauf im Simulator — die Abnahme, die der Plan verlangt:
// „Ordner-Import eines synthetischen, verschachtelten Testbaums erhaelt die
// Struktur, dedupliziert, ist abbrechbar; Bibliothek zuruecksetzen leert
// sauber; danach funktioniert ein erneuter Import."
//
// Warum als Test und nicht als Klickstrecke: der Dateiauswahl-Dialog laesst sich
// nicht sinnvoll fernsteuern, und ein Bildschirmfoto beweist ohnehin nichts
// ueber Struktur, Dedupe oder Abbruch. Hier laeuft dieselbe Kette, die auch der
// Knopf ausloest — `AppModel.importFolder(at:)` → `LibraryImporter` → Index —,
// nur eben nachpruefbar und wiederholbar.
//
// Getestet wird gegen die ECHTE Bibliothek der App im Simulator-Container. Das
// ist Absicht: nur so ist belegt, dass Wurzel, Support-Ordner und Index im
// Zusammenspiel stimmen. Jeder Test beginnt und endet mit einem Reset.
//
// Keine echten `.sid`-Dateien: alle Fixtures entstehen zur Laufzeit.
@MainActor
final class LibraryImportIntegrationTests: XCTestCase {

    private enum MetadataImport {
        case stil
        case songlengths
    }

    private let fm = FileManager.default
    private var model: AppModel!
    /// Quellbaum ausserhalb der Bibliothek, wird nach jedem Test geloescht.
    private var source: URL!
    /// Eigene UserDefaults-Suite, damit der Test nichts im produktiven
    /// Speicher der Test-App hinterlaesst (Review-Fund 2026-08-17).
    // Ein stabiler Name verhindert eine neue zurückbleibende plist je Test.
    private let suiteName = "vsp-tests-library-import"
    private var defaults: UserDefaults!

    override func setUp() async throws {
        try await super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        model = AppModel(defaults: defaults, listeningFileURL: nil)
        source = fm.temporaryDirectory.appendingPathComponent("vicious-import-\(UUID().uuidString)")
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        await resetLibrary()
    }

    override func tearDown() async throws {
        if let source { try? fm.removeItem(at: source) }
        await resetLibrary()
        await model.metadataIndex.suspend()
        model.savedSearches.flush()
        model.playbackOptions.cancelSleepTimer()
        model.playbackOptions.flush()
        model = nil
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        try await super.tearDown()
    }

    // MARK: - Hilfen

    private func makeSidFixture(title: String, payload: [UInt8]) -> Data {
        SIDFixtureBuilder.psid(
            playAddress: 0x1003,
            flags: 0x14,
            title: title,
            author: "Test Author",
            info: "2026 Vicious Test",
            program: payload
        )
    }

    @discardableResult
    private func write(_ relativePath: String, payload: [UInt8] = [0x60, 0xEA, 0xEA, 0xEA]) throws -> URL {
        let url = source.appendingPathComponent(relativePath)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try makeSidFixture(title: url.deletingPathExtension().lastPathComponent, payload: payload).write(to: url)
        return url
    }

    private func waitForImport() async {
        await awaitState(model.$importProgress, timeout: 30) { $0 == nil }
        XCTAssertNil(model.importTask)
    }

    private func waitForLibrary() async {
        await model.services.libraryReloadTask?.value
    }

    private func waitForReset() async {
        await model.services.resetTask?.value
    }

    private func resetLibrary(keepFavorites: Bool = false) async {
        model.resetLibrary(keepFavorites: keepFavorites)
        await waitForReset()
        await waitForLibrary()
    }

    private func importSource() async {
        model.importFolder(at: source)
        await waitForImport()
        await waitForLibrary()
    }

    // MARK: - Struktur, Filter, Dedupe

    func testSuccessfulImportPublishesItsIndexWithoutAnotherScan() async throws {
        let standardServices = model.services
        let library = try XCTUnwrap(standardServices.library)
        let scanGate = LibraryScanGate()
        await scanGate.release()
        model.services = PlayerServices(library: library, refreshLibraryIndex: scanGate.refresh)
        defer { model.services = standardServices }
        try write("New.sid")

        await importSource()
        let scansAfterImport = await scanGate.scanCount
        XCTAssertEqual(scansAfterImport, 0)
        XCTAssertEqual(model.tracks.map(\.id), ["New.sid"])
        XCTAssertNil(model.libraryRefreshError)

        model.refreshLibrary()
        await waitForLibrary()
        let scansAfterRefresh = await scanGate.scanCount
        XCTAssertEqual(scansAfterRefresh, 1)
    }

    func testImportSupersedesAnOlderScanAndKeepsItsIndexErrorUntilRetry() async throws {
        let privateRoot = fm.temporaryDirectory.appendingPathComponent("ViciousIndexRetry-\(UUID().uuidString)")
        let root = privateRoot.appendingPathComponent("Library")
        let library = MusicLibrary(root: root, supportDirectory: privateRoot.appendingPathComponent("Index"))
        let standardServices = model.services
        let scanGate = LibraryScanGate()
        model.services = PlayerServices(library: library, refreshLibraryIndex: scanGate.refresh)
        let locked = root.appendingPathComponent("Locked", isDirectory: true)
        try fm.createDirectory(at: locked, withIntermediateDirectories: false)
        defer {
            model.services = standardServices
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
            try? fm.removeItem(at: privateRoot)
        }
        try write("New.sid")

        model.refreshLibrary()
        guard await XCTWaiter.fulfillment(of: [scanGate.firstScanComplete], timeout: 5) == .completed else {
            await scanGate.release()
            await waitForLibrary()
            return XCTFail("Der alte Scan hat den Haltepunkt nicht erreicht.")
        }
        do {
            try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        } catch {
            await scanGate.release()
            await waitForLibrary()
            throw error
        }
        XCTAssertTrue(model.importFolder(at: source))
        await waitForImport()
        XCTAssertNotNil(model.libraryRefreshError, "Der Import meldet seinen eigenen Scanfehler.")

        await scanGate.release()
        await waitForLibrary()
        let scansAfterImport = await scanGate.scanCount
        XCTAssertEqual(scansAfterImport, 2, "Der Importabschluss fordert einen neueren Abgleich an.")

        let report = try XCTUnwrap(model.lastImportReport)
        XCTAssertEqual(report.imported, 1)
        XCTAssertTrue(report.failed.isEmpty)
        XCTAssertTrue(model.tracks.isEmpty)
        XCTAssertNotNil(model.libraryRefreshError)

        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
        model.refreshLibrary()
        await waitForLibrary()
        XCTAssertNil(model.libraryRefreshError)
        XCTAssertEqual(model.tracks.map(\.id), ["New.sid"])
        XCTAssertEqual(model.lastImportReport, report)
    }

    func testFolderImportKeepsStructureAndIgnoresForeignFiles() async throws {
        try write("Demos/Intro.sid")
        try write("Musicians/T/Tel_Jeroen/Cybernoid.sid", payload: [0x60, 0x01])
        try write("Musicians/H/Hubbard_Rob/Commando.sid", payload: [0x60, 0x02])
        // Diese beiden duerfen NICHT in der Bibliothek landen.
        try "kein SID".write(
            to: source.appendingPathComponent("Demos/liesmich.txt"),
            atomically: true, encoding: .utf8)
        try Data([0, 1, 2]).write(to: source.appendingPathComponent("Demos/cover.png"))

        await importSource()

        let ids = Set(model.tracks.map(\.id))
        XCTAssertEqual(
            ids,
            [
                "Demos/Intro.sid",
                "Musicians/T/Tel_Jeroen/Cybernoid.sid",
                "Musicians/H/Hubbard_Rob/Commando.sid",
            ], "Die Unterordnerstruktur muss 1:1 erhalten bleiben.")

        XCTAssertFalse(ids.contains { $0.hasSuffix(".txt") || $0.hasSuffix(".png") })

        // Die Dateien liegen auch wirklich dort, nicht nur im Index.
        let root = try XCTUnwrap(model.libraryRoot)
        for id in ids {
            XCTAssertTrue(
                fm.fileExists(atPath: root.appendingPathComponent(id).path),
                "Fehlt auf der Platte: \(id)")
        }

        // Der Ordnerbaum, den die Bibliotheksansicht zeichnet.
        XCTAssertEqual(model.folderTree.totalEntryCount, 3)
        XCTAssertEqual(Set(model.folderTree.subfolders.map(\.name)), ["Demos", "Musicians"])

        let report = try XCTUnwrap(model.lastImportReport)
        XCTAssertEqual(report.imported, 3)
        XCTAssertTrue(report.failed.isEmpty)
        XCTAssertFalse(report.wasCancelled)
    }

    func testSecondImportOfTheSameFolderSkipsEverything() async throws {
        try write("A/one.sid", payload: [0x60, 0x11])
        try write("A/B/two.sid", payload: [0x60, 0x22])

        await importSource()
        XCTAssertEqual(model.tracks.count, 2)

        // Genau dieselbe Quelle noch einmal: nichts Neues, nichts doppelt.
        await importSource()
        XCTAssertEqual(model.tracks.count, 2, "Ein zweiter Import darf nichts verdoppeln.")

        let report = try XCTUnwrap(model.lastImportReport)
        XCTAssertEqual(report.imported, 0)
        XCTAssertEqual(report.skipped, 2)
    }

    func testSameNameDifferentContentDoesNotOverwrite() async throws {
        try write("A/tune.sid", payload: [0x60, 0xAA])
        await importSource()
        XCTAssertEqual(model.tracks.count, 1)

        // Gleicher Zielpfad, anderer Inhalt: die vorhandene Datei darf nicht
        // verlorengehen, die neue braucht einen eigenen Namen.
        try write("A/tune.sid", payload: [0x60, 0xBB])
        await importSource()

        XCTAssertEqual(model.tracks.count, 2, "Bei Namenskollision darf nichts ueberschrieben werden.")
        XCTAssertTrue(model.tracks.contains { $0.id == "A/tune.sid" })
    }

    // MARK: - Abbruch

    func testCancelLeavesLibraryUsableAndAllowsAnotherImport() async throws {
        let gate = try await startImportWithBlockedDestination()
        defer { gate.release() }
        model.cancelImport()
        gate.release()
        await waitForImport()
        await waitForLibrary()

        let report = try XCTUnwrap(model.lastImportReport)
        let partialCount = model.tracks.count
        XCTAssertTrue(report.wasCancelled)
        XCTAssertEqual(report.imported, partialCount)
        XCTAssertTrue(report.failed.isEmpty)
        XCTAssertGreaterThanOrEqual(partialCount, 8)
        XCTAssertLessThan(partialCount, 10)
        let root = try XCTUnwrap(model.services.library?.root)
        let files = try fm.contentsOfDirectory(atPath: root.appendingPathComponent("Bulk").path)
        XCTAssertEqual(Set(model.tracks.map(\.id)), Set(files.map { "Bulk/" + $0 }))

        let retryStarted = model.importFolder(at: source)
        XCTAssertTrue(retryStarted)
        let retry = try XCTUnwrap(retryStarted ? model.importTask : nil)
        await retry.value
        XCTAssertNil(model.importProgress)
        XCTAssertNil(model.importTask)
        await waitForLibrary()

        XCTAssertEqual(model.tracks.count, 10)
        XCTAssertEqual(Set(model.tracks.map(\.id)), Set((0..<10).map { "Bulk/\($0).sid" }))
        let retryReport = try XCTUnwrap(model.lastImportReport)
        XCTAssertEqual(retryReport.imported, 10 - partialCount)
        XCTAssertEqual(retryReport.skipped, partialCount)
        XCTAssertTrue(retryReport.failed.isEmpty)
        XCTAssertFalse(retryReport.wasCancelled)

    }

    private func startImportWithBlockedDestination() async throws -> ImportDestinationGate {
        for index in 0..<10 {
            try write("Bulk/\(index).sid", payload: [0x60, UInt8(index)])
        }
        let original = try XCTUnwrap(model.services.library)
        let gate = ImportDestinationGate(destination: original.url(forRelativePath: "Bulk/8.sid"))
        let library = MusicLibrary(
            root: original.root, supportDirectory: original.supportDirectory, fileManager: gate,
            excludedFolderNames: original.excludedFolderNames, indexFileName: original.indexFileName)
        // Das per Test neu erzeugte Modell verwendet diese Dienste bis zum
        // Tear-down, damit laufende Import- und Index-Tasks erreichbar bleiben.
        model.services = PlayerServices(library: library)
        var returnedGate = false
        defer { if !returnedGate { gate.release() } }

        let started = model.importFolder(at: source)
        XCTAssertTrue(started)
        let runningImport = try XCTUnwrap(started ? model.importTask : nil)
        let ready = await XCTWaiter.fulfillment(of: [gate.reached], timeout: 30)
        if ready != .completed {
            runningImport.cancel()
            gate.release()
            await runningImport.value
            await waitForLibrary()
        }
        _ = try XCTUnwrap(ready == .completed ? gate : nil, "Der Import hat das neunte Kopierziel nicht erreicht.")
        XCTAssertNotNil(model.importTask)
        returnedGate = true
        return gate
    }

    // MARK: - Zuruecksetzen

    func testResetEmptiesLibraryAndImportWorksAgain() async throws {
        try write("A/one.sid", payload: [0x60, 0x31])
        try write("A/B/two.sid", payload: [0x60, 0x32])
        try write("C/three.sid", payload: [0x60, 0x33])
        await importSource()
        XCTAssertEqual(model.tracks.count, 3)

        await resetLibrary()

        XCTAssertTrue(model.tracks.isEmpty, "Nach dem Zuruecksetzen darf kein Titel uebrig sein.")
        XCTAssertEqual(model.folderTree.totalEntryCount, 0)

        // Die Wurzel selbst muss bleiben — auf iOS ist das `Documents/`, und ohne
        // sie schluege der naechste Import fehl.
        let root = try XCTUnwrap(model.libraryRoot)
        var isDir: ObjCBool = false
        XCTAssertTrue(fm.fileExists(atPath: root.path, isDirectory: &isDir) && isDir.boolValue)
        let leftovers = (try? fm.contentsOfDirectory(atPath: root.path)) ?? []
        XCTAssertTrue(leftovers.isEmpty, "In der Wurzel liegt noch: \(leftovers)")

        // Zweimal zuruecksetzen ist kein Fehler.
        await resetLibrary()
        XCTAssertTrue(model.tracks.isEmpty)

        // Und danach geht es wieder von vorn los.
        await importSource()
        XCTAssertEqual(model.tracks.count, 3, "Nach dem Zuruecksetzen muss ein erneuter Import funktionieren.")
    }

    // Regression: „Zuruecksetzen" ist eine EXKLUSIVE Bibliotheksoperation.
    // Solange es laeuft, darf kein Import starten — er kopierte sonst in einen
    // Ordner, den der Reset gerade leert, und waere sofort wieder weg.
    //
    // Der Test bleibt bewusst ohne `await` zwischen Reset-Start und
    // Importversuch: `resetLibrary` setzt `resetTask` synchron, und ohne
    // Unterbrechung bleibt der MainActor bis zur Pruefung in unserer Hand. So
    // trifft der Importversuch garantiert das offene Reset-Fenster.
    func testImportIsRefusedWhileResetIsRunning() async throws {
        try write("A/one.sid", payload: [0x60, 0x61])
        await importSource()
        XCTAssertEqual(model.tracks.count, 1)

        model.resetLibrary(keepFavorites: true)
        XCTAssertNotNil(model.services.resetTask, "Das Zuruecksetzen laeuft noch nicht.")

        model.importFolder(at: source)
        XCTAssertNil(model.importTask, "Waehrend des Zuruecksetzens darf kein Import starten.")
        XCTAssertNil(model.importProgress)
        XCTAssertNotNil(model.errorMessage, "Der abgelehnte Import muss gemeldet werden.")

        await waitForReset()
        await waitForLibrary()
        XCTAssertTrue(model.tracks.isEmpty, "Der Reset muss trotzdem sauber durchlaufen.")
    }

    // Regression: der Reset wartet das Ende eines laufenden Imports ab, statt
    // ihm nur `cancel()` zuzurufen. Sonst schriebe der noch laufende
    // Kopierauftrag nach dem Loeschen eine Datei zurueck — die Bibliothek waere
    // nach dem Zuruecksetzen nicht leer.
    func testResetWaitsForTheRunningImportAndLeavesNothingBehind() async throws {
        let gate = try await startImportWithBlockedDestination()
        defer { gate.release() }
        let runningImport = try XCTUnwrap(model.importTask)

        model.resetLibrary(keepFavorites: true)
        XCTAssertTrue(runningImport.isCancelled)
        gate.release()
        await waitForReset()

        XCTAssertNil(
            model.importTask,
            "Der Reset war fertig, obwohl der Import noch lief — er hat nicht abgewartet.")
        let root = try XCTUnwrap(model.services.library?.root)
        let leftovers = try fm.contentsOfDirectory(atPath: root.path)
        XCTAssertTrue(leftovers.isEmpty, "Nach dem Zuruecksetzen liegt noch etwas in der Wurzel: \(leftovers)")

        await waitForLibrary()
        XCTAssertTrue(model.tracks.isEmpty)
    }

    func testResetKeepsFavoritesWhenAsked() async throws {
        try write("A/one.sid", payload: [0x60, 0x41])
        await importSource()
        model.toggleFavorite("A/one.sid")
        XCTAssertTrue(model.isFavorite("A/one.sid"))

        await resetLibrary(keepFavorites: true)
        XCTAssertTrue(
            model.isFavorite("A/one.sid"),
            "Mit eingeschaltetem Favoriten-behalten duerfen sie nicht verschwinden.")

        await resetLibrary(keepFavorites: false)
        XCTAssertFalse(model.isFavorite("A/one.sid"))
    }

    func testResetBlocksNewEstimatesDuringTrackAndSubtuneChanges() async throws {
        try write("one.sid", payload: [0x60, 0xEA, 0xEA, 0x60])
        let second = try write("two.sid", payload: [0x60, 0xEA, 0x00, 0x60])
        var data = try Data(contentsOf: second)
        data[0x0F] = 2
        try data.write(to: second)
        await importSource()
        let resolver = model.lengthResolver
        let barrier = ResetEstimateBarrier()
        model.lengthEstimation = SongLengthEstimateController(resolver: resolver) { resolver, ticket in
            await barrier.wait()
            resolver.storeIfCurrent(ticket: ticket, seconds: 123)
            return 123
        }
        XCTAssertTrue(model.loadTrack(id: "one.sid", autoplay: false))
        let md5 = try XCTUnwrap(model.currentMD5)
        let running = try XCTUnwrap(model.lengthEstimation.runningTask)
        model.lengthCache.store(md5: md5, subtune: 0, seconds: 42)

        model.resetLibrary(keepFavorites: true)
        XCTAssertNotNil(model.services.resetTask)
        // Der Reset wartet am alten Task; die Dateien sind noch verfuegbar.
        XCTAssertTrue(model.loadTrack(id: "two.sid", autoplay: false))
        XCTAssertNil(model.lengthEstimation.runningTask, "Titelwechsel darf keinen Schaetzer starten")
        model.setSubtune(1)
        XCTAssertEqual(model.coordinator.currentSubtune, 1)
        XCTAssertNil(model.lengthEstimation.runningTask, "Subtunewechsel darf keinen Schaetzer starten")
        XCTAssertFalse(resolver.isEstimating)
        XCTAssertEqual(
            model.lengthCache.length(md5: md5, subtune: 0), 42,
            "Vor dem Ende des alten Tasks darf der Cache noch nicht geleert sein")
        let secondMD5 = model.currentMD5
        model.cancelLengthEstimate()
        await barrier.release()
        await running.value
        await waitForReset()
        await waitForLibrary()
        XCTAssertNil(model.lengthCache.length(md5: md5, subtune: 0))
        if let secondMD5 {
            XCTAssertNil(model.lengthCache.length(md5: secondMD5, subtune: 1))
        }
        XCTAssertNil(model.lengthEstimation.runningTask)
        XCTAssertTrue(model.tracks.isEmpty)
    }

    func testFailedResetPreservesTrackPositionSessionFavoritesAndLibrary() async throws {
        try write("A/one.sid")
        await importSource()
        XCTAssertTrue(model.loadTrack(id: "A/one.sid", autoplay: false))
        model.cancelLengthEstimate()
        model.coordinator.seek(seconds: 12)
        model.toggleFavorite("A/one.sid")
        model.saveSessionState()
        let md5 = try XCTUnwrap(model.currentMD5)
        model.lengthCache.store(md5: md5, subtune: 0, seconds: 99)
        model.computedLength = 99
        let tracks = model.tracks
        let session = defaults.dictionaryRepresentation()
        let root = try XCTUnwrap(model.libraryRoot)
        let link = root.appendingPathComponent("outside-link")
        try fm.createSymbolicLink(at: link, withDestinationURL: source)
        defer { try? fm.removeItem(at: link) }

        model.resetLibrary(keepFavorites: false)
        await waitForReset()

        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(model.currentTrackID, "A/one.sid")
        XCTAssertEqual(model.coordinator.elapsedSeconds, 12)
        XCTAssertFalse(model.coordinator.isPlaying)
        XCTAssertEqual(model.tracks, tracks)
        XCTAssertTrue(model.isFavorite("A/one.sid"))
        XCTAssertEqual(model.computedLength, 99)
        XCTAssertEqual(model.lengthCache.length(md5: md5, subtune: 0), 99)
        for key in [AppModel.Keys.lastTrackID, AppModel.Keys.lastSubtune, AppModel.Keys.lastPosition] {
            XCTAssertEqual(defaults.object(forKey: key) as? NSObject, session[key] as? NSObject)
        }
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("A/one.sid").path))
    }

    func testSelectionPreparesWhilePausedAndContinuesPlayingChanges() async throws {
        try write("A/one.sid", payload: [0x60, 0xEA, 0xEA, 0x60])
        try write("B/two.sid", payload: [0x60, 0xEA, 0xEA, 0x60])
        await importSource()
        model.select(trackID: "A/one.sid")
        XCTAssertEqual(model.currentTrackID, "A/one.sid")
        XCTAssertFalse(model.coordinator.isPlaying)
        model.togglePlayPause()
        XCTAssertTrue(model.coordinator.isPlaying)
        model.togglePlayPause()
        XCTAssertTrue(model.coordinator.isPaused)
        model.select(trackID: "B/two.sid")
        XCTAssertEqual(model.currentTrackID, "B/two.sid")
        XCTAssertFalse(model.coordinator.isPlaying)
        XCTAssertFalse(model.coordinator.isPaused)
        model.togglePlayPause()
        XCTAssertTrue(model.coordinator.isPlaying)
        model.select(trackID: "A/one.sid")
        XCTAssertTrue(model.coordinator.isPlaying)
        XCTAssertEqual(model.coordinator.elapsedSeconds, 0)

        let bad = try XCTUnwrap(model.libraryRoot).appendingPathComponent("Bad.sid")
        try Data([1, 2, 3]).write(to: bad)
        model.coordinator.stop()
        model.togglePlayPause()
        model.select(trackID: "Bad.sid")
        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(model.currentTrackID, "A/one.sid")
        XCTAssertTrue(model.coordinator.isPlaying)
        model.select(trackID: "Missing.sid")
        XCTAssertEqual(model.currentTrackID, "A/one.sid")
        XCTAssertTrue(model.coordinator.isPlaying)
        model.coordinator.stop()
    }

    // MARK: - Fremdablage (Finder-Dateifreigabe)

    // Weg B des Plans: der Nutzer legt ueber den Finder Dateien direkt in
    // `Documents/` ab oder loescht welche. Die App muss das beim naechsten
    // Vordergrundwechsel bemerken — sonst fuehlt sich dieser Importweg kaputt an.
    func testRefreshPicksUpOutsideChanges() async throws {
        try write("A/one.sid", payload: [0x60, 0x51])
        await importSource()
        XCTAssertEqual(model.tracks.count, 1)

        let root = try XCTUnwrap(model.libraryRoot)

        // Von aussen hinzugefuegt.
        let smuggled = root.appendingPathComponent("Fremd/extern.sid")
        try fm.createDirectory(at: smuggled.deletingLastPathComponent(), withIntermediateDirectories: true)
        try makeSidFixture(title: "Extern", payload: [0x60, 0x52]).write(to: smuggled)

        model.refreshLibrary()
        await waitForLibrary()
        XCTAssertTrue(
            model.tracks.contains { $0.id == "Fremd/extern.sid" },
            "Von aussen abgelegte Dateien muessen auftauchen.")

        // Von aussen geloescht.
        try fm.removeItem(at: smuggled)
        model.refreshLibrary()
        await waitForLibrary()
        XCTAssertFalse(
            model.tracks.contains { $0.id == "Fremd/extern.sid" },
            "Von aussen geloeschte Dateien muessen verschwinden.")
    }

    // MARK: - Review-Fund 2026-08-17

    /// Der Shuffle-Sonderfall von `restoreSessionIfPossible` mit einer ECHTEN,
    /// ladbaren Bibliothek.
    ///
    /// Der bisherige Test dazu setzte die Bibliothek absichtlich leer — die
    /// Methode kehrte schon an `guard !tracks.isEmpty` zurueck und erreichte
    /// weder den Shuffle-Zweig noch die Wiederherstellung. Er waere auch nach
    /// dem Entfernen der zugesagten Sonderregel gruen geblieben.
    func testShuffleRestorePreparesARandomTrackInsteadOfTheSavedOne() async throws {
        try write("A/eins.sid", payload: [0x60, 0x01])
        try write("A/zwei.sid", payload: [0x60, 0x02])
        await importSource()
        XCTAssertEqual(model.tracks.count, 2)

        let gespeichert = try XCTUnwrap(model.tracks.first).id
        defaults.set(gespeichert, forKey: "lastTrackID")
        model.setCurrentTrackID(nil)

        // Mit Shuffle: irgendein Titel wird bereitgestellt, aber NICHT gespielt
        // und nicht zwingend der gespeicherte.
        model.shuffle = true
        model.restoreSessionIfPossible()
        let vorbereitet = try XCTUnwrap(
            model.currentTrackID,
            "Shuffle muss einen Titel bereitstellen")
        XCTAssertTrue(model.tracks.contains { $0.id == vorbereitet })
        XCTAssertFalse(model.coordinator.isPlaying, "Shuffle stellt nur bereit, es spielt nicht los")

        // Ohne Shuffle: genau der gespeicherte Titel kommt zurueck.
        model.setCurrentTrackID(nil)
        model.shuffle = false
        model.restoreSessionIfPossible()
        XCTAssertEqual(
            model.currentTrackID, gespeichert,
            "Ohne Shuffle wird der gespeicherte Titel wiederhergestellt")
        XCTAssertFalse(model.coordinator.isPlaying)
    }

    // MARK: - Review-Fund 2026-08-20

    /// Der Shuffle-Zweig muss auch dann greifen, wenn die gespeicherte ID gar
    /// nicht mehr existiert.
    ///
    /// Der Test oben allein reichte nicht: Dort ist die gespeicherte ID gueltig,
    /// und die normale Wiederherstellung haette denselben Titel geladen. Entfernt
    /// jemand den Shuffle-Sonderfall, bliebe er gruen. Mit einer UNGUELTIGEN ID
    /// scheitert die normale Wiederherstellung an ihrer eigenen Pruefung — es
    /// kann also nur der Shuffle-Zweig sein, der hier noch einen Titel bereitlegt.
    func testShuffleRestoreWorksEvenWhenTheSavedTrackIsGone() async throws {
        try write("A/eins.sid", payload: [0x60, 0x01])
        try write("A/zwei.sid", payload: [0x60, 0x02])
        await importSource()

        defaults.set("Gibt/Es/Nicht.sid", forKey: "lastTrackID")
        model.setCurrentTrackID(nil)
        model.shuffle = true

        model.restoreSessionIfPossible()

        let vorbereitet = try XCTUnwrap(
            model.currentTrackID,
            "Shuffle muss auch ohne brauchbare gespeicherte ID einen Titel bereitstellen")
        XCTAssertTrue(model.tracks.contains { $0.id == vorbereitet })
        XCTAssertFalse(model.coordinator.isPlaying)
        XCTAssertEqual(
            defaults.string(forKey: "lastTrackID"), "Gibt/Es/Nicht.sid",
            "Die gespeicherte Sitzung darf die Zufallsvorbereitung nicht mitbekommen")
    }

    /// Ohne frueheren Sitzungsstand darf ein Shuffle-Start auch keinen anlegen.
    ///
    /// `loadTrack` speichert die geladene ID selbst, wenn die
    /// Sitzungswiederherstellung eingeschaltet ist. Der Shuffle-Zweig legte den
    /// vorherigen Stand nur mit `if let` zurueck — war vorher gar nichts
    /// gespeichert, blieb die zufaellige ID stehen und tauchte spaeter, nach dem
    /// Ausschalten von Shuffle, als angeblich letzter Nutzungsstand wieder auf
    /// (Review-Fund 2026-08-20).
    func testShuffleStartWithoutAPreviousSessionLeavesNoSession() async throws {
        try write("A/eins.sid", payload: [0x60, 0x01])
        try write("A/zwei.sid", payload: [0x60, 0x02])
        await importSource()

        defaults.removeObject(forKey: "lastTrackID")
        defaults.removeObject(forKey: "lastSubtune")
        defaults.removeObject(forKey: "lastPosition")
        model.setCurrentTrackID(nil)
        model.shuffle = true

        model.restoreSessionIfPossible()

        XCTAssertNotNil(model.currentTrackID, "Shuffle stellt trotzdem einen Titel bereit")
        XCTAssertNil(
            defaults.object(forKey: "lastTrackID"),
            "Ohne frueheren Stand darf kein Titel als Sitzung zurueckbleiben")
        XCTAssertNil(
            defaults.object(forKey: "lastSubtune"),
            "Ohne frueheren Stand darf kein Subtune als Sitzung zurueckbleiben")
        XCTAssertNil(
            defaults.object(forKey: "lastPosition"),
            "Ohne frueheren Stand darf keine Position als Sitzung zurueckbleiben")
    }

    // MARK: - Import von STIL und Songlaengen

    /// Review-Fund 2026-08-25: Der Kopiervorgang lief als losgelassener
    /// `Task.detached`. Zwei kurz aufeinanderfolgende Auswahlen schrieben beide
    /// dasselbe Ziel, und zuletzt gewann der LANGSAMERE — die App arbeitete
    /// danach mit einer anderen Datei als der zuletzt gewaehlten.
    func testZweiterSTILImportGewinntGegenDenErsten() async throws {
        try await assertSecondMetadataImportWins(.stil)
    }

    /// Derselbe Schutz gilt fuer die zweite Importstrecke. Ein reiner STIL-Test
    /// wuerde eine spaetere Regression in `importSonglengths` nicht bemerken.
    func testZweiterSonglengthsImportGewinntGegenDenErsten() async throws {
        try await assertSecondMetadataImportWins(.songlengths)
    }

    /// Startet den zweiten Auftrag erst, wenn der erste nachweislich im Leser
    /// wartet. Gegen die alte, unkoordinierte Implementierung schreibt der erste
    /// Auftrag nach seiner Freigabe zuletzt und dieser Test wird rot.
    private func assertSecondMetadataImportWins(_ kind: MetadataImport) async throws {
        let oldURL = source.appendingPathComponent("metadata-old.txt")
        let newURL = source.appendingPathComponent("metadata-new.txt")
        let oldText: String
        let newText: String

        switch kind {
        case .stil:
            oldText = "/MUSICIANS/A/Alt/AltesStueck.sid\nCOMMENT: Erste Auswahl.\n"
            newText = "/MUSICIANS/N/Neu/NeuesStueck.sid\nCOMMENT: Zweite Auswahl.\n"
        case .songlengths:
            oldText = "[Database]\naaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa=1:00\n"
            newText = "[Database]\nbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb=2:00\n"
        }
        try oldText.write(to: oldURL, atomically: true, encoding: .utf8)
        try newText.write(to: newURL, atomically: true, encoding: .utf8)

        let reachedRead = XCTestExpectation(description: "Erste Metadatenauswahl erreicht Leseschranke")
        let barrier = ImportReadBarrier(blockedURL: oldURL, reached: reachedRead)
        model.services.importDataLoader = { url in
            try await barrier.load(url)
        }

        startMetadataImport(kind, from: oldURL)
        let firstImport = try XCTUnwrap(metadataImportTask(kind))
        guard await XCTWaiter.fulfillment(of: [reachedRead], timeout: 5) == .completed else {
            await barrier.release()
            XCTFail("Der erste Metadaten-Import erreichte die kontrollierte Lesesperre nicht.")
            return
        }

        // Jetzt ist der alte Auftrag sicher offen. Erst in diesem Zustand wird
        // die zweite Auswahl eingereicht; danach darf nur sie noch schreiben.
        startMetadataImport(kind, from: newURL)
        let secondImport = try XCTUnwrap(metadataImportTask(kind))

        // Die zweite Auswahl storniert den ersten Zugriff, dessen
        // Leseschranke die Stornierung weitergibt.
        let finished = XCTestExpectation(description: "Zweiter Metadaten-Import beendet")
        Task {
            await secondImport.value
            finished.fulfill()
        }
        let result = await XCTWaiter.fulfillment(of: [finished], timeout: 5)
        await barrier.release()
        guard result == .completed else {
            firstImport.cancel()
            secondImport.cancel()
            XCTFail("Der zweite Metadaten-Import wurde nicht rechtzeitig fertig.")
            return
        }
        await firstImport.value
        await metadataLoadTask(kind)?.value

        let destination = try XCTUnwrap(metadataDestination(kind))
        XCTAssertEqual(
            try Data(contentsOf: destination), Data(newText.utf8),
            "Auf der Platte muss exakt die zuletzt gewaehlte Datei stehen")

        switch kind {
        case .stil:
            model.setCurrentTrackID("NeuesStueck.sid")
            XCTAssertNotNil(
                model.currentSTILInfo,
                "Geladen sein muss der STIL-Bestand der zweiten Auswahl")
            model.setCurrentTrackID("AltesStueck.sid")
            XCTAssertNil(model.currentSTILInfo)
        case .songlengths:
            XCTAssertEqual(
                model.songlengthDB?.lengths(forMD5: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"),
                [120])
            XCTAssertNil(model.songlengthDB?.lengths(forMD5: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"))
        }
    }

    private func startMetadataImport(_ kind: MetadataImport, from url: URL) {
        switch kind {
        case .stil: model.importSTIL(from: url)
        case .songlengths: model.importSonglengths(from: url)
        }
    }

    private func metadataImportTask(_ kind: MetadataImport) -> Task<Void, Never>? {
        switch kind {
        case .stil: model.services.stilImportTask
        case .songlengths: model.services.songlengthImportTask
        }
    }

    private func metadataLoadTask(_ kind: MetadataImport) -> Task<Void, Never>? {
        switch kind {
        case .stil: model.services.stilLoadTask
        case .songlengths: model.services.songlengthLoadTask
        }
    }

    private func metadataDestination(_ kind: MetadataImport) -> URL? {
        switch kind {
        case .stil: model.stilFileURL
        case .songlengths: model.songlengthsFileURL
        }
    }

}
