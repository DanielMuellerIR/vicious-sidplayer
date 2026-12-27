import XCTest
import ViciousSIDTestSupport
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif
@testable import ViciousSIDPlayerCore

final class PartialLibraryScanTests: XCTestCase {

    private var root: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory
            .appendingPathComponent("vsp-scan-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: root)
    }

    #if os(Windows)
        func testEquivalentFileNamesDoNotProduceDuplicateIDs() throws {
            for name in ["Café.sid", "Cafe\u{301}.sid"] {
                try Data().write(to: root.appendingPathComponent(name))
            }
            let scan = try MusicLibrary.scanFolderAllowingPartialResults(root)
            XCTAssertNotNil(scan.traversalError)
            XCTAssertEqual(scan.entries.count, 1)
            XCTAssertThrowsError(try MusicLibrary.scanFolder(root))
        }
    #endif

    // MARK: - Ordner-Scan

    /// Eine minimale, gueltige PSID-Datei — echte SID-Dateien duerfen nicht ins
    /// Repo (Urheberrecht).
    private func writeSID(_ relativePath: String) throws {
        let url = root.appendingPathComponent(relativePath)
        try fm.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        try SIDFixtureBuilder.psid(playAddress: 0x1003, program: [0x60, 0xea]).write(to: url)
    }

    /// Ueberspringt einen Test, der Unlesbarkeit ueber Dateirechte herstellt,
    /// wenn der Testlauf als root laeuft.
    ///
    /// Root umgeht die Rechtebits: Ein `chmod 000` bleibt fuer ihn lesbar. Der
    /// Test scheiterte dann nicht am Produktcode, sondern an einer
    /// Voraussetzung, die es gar nicht gibt. Genau das ist der Fall im
    /// Linux-CI: Der Job laeuft im Container `swift:6.0` als UID 0. Dieselbe
    /// Vorsichtsmassnahme steht in `LibraryTests` (Review-Fund 2026-08-20).
    private func skipIfRootIgnoresFilePermissions() throws {
        #if os(Windows)
            throw XCTSkip("Dieses Szenario setzt POSIX-Modusbits voraus. Windows benutzt ACLs.")
        #else
            try XCTSkipIf(
                geteuid() == 0,
                "Laeuft als root: Dateirechte greifen nicht, die Voraussetzung dieses Tests fehlt.")
        #endif
    }

    /// Ein Unterordner ohne Leserecht (0o000).
    private func makeUnreadableFolder(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
        return url
    }

    func testTeilergebnisBehaeltDieLesbarenDateien() throws {
        try skipIfRootIgnoresFilePermissions()
        // Review-Fund 2026-08-17: Ein einziger unlesbarer Unterordner liess
        // auch alle bereits gefundenen, LESBAREN Titel verschwinden — die App
        // meldete dann „Keine .sid Dateien gefunden".
        try writeSID("Lesbar/eins.sid")
        try writeSID("Lesbar/zwei.sid")
        // Erst befuellen, DANN sperren — sonst laesst sich nichts hineinlegen.
        try writeSID("Gesperrt/versteckt.sid")
        let gesperrt = root.appendingPathComponent("Gesperrt", isDirectory: true)
        defer {
            try? fm.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: gesperrt.path)
        }
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: gesperrt.path)

        let ergebnis = try MusicLibrary.scanFolderAllowingPartialResults(root)

        XCTAssertEqual(
            ergebnis.entries.map(\.relativePath).sorted(),
            ["Lesbar/eins.sid", "Lesbar/zwei.sid"],
            "Die lesbaren Titel muessen erhalten bleiben")
        XCTAssertNotNil(
            ergebnis.traversalError,
            "Der unlesbare Ast muss ausdruecklich gemeldet werden")

        // Der Alles-oder-nichts-Weg fuer die Bibliothek bleibt unveraendert.
        XCTAssertThrowsError(try MusicLibrary.scanFolder(root))
    }

    func testAusgeschlossenerAstScheitertNichtAmGanzenScan() throws {
        // Review-Fund 2026-08-17: Der Enumerator betrat den ausgeschlossenen
        // Ast trotzdem; ein Problem darin liess den gesamten Abgleich werfen und
        // hielt die sichtbare Bibliothek auf dem alten Indexstand fest.
        try writeSID("Musik/titel.sid")
        let inbox = try makeUnreadableFolder("Inbox")
        defer {
            try? fm.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: inbox.path)
        }

        let eintraege = try MusicLibrary.scanFolder(root, excludedFolderNames: ["Inbox"])

        XCTAssertEqual(eintraege.map(\.relativePath), ["Musik/titel.sid"])
    }

    // MARK: - Prozessor
}
