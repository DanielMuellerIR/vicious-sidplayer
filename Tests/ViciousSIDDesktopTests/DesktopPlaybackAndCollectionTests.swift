import Foundation
import XCTest
import ViciousSIDPlayerCore
import ViciousSIDTestSupport
@testable import ViciousSIDDesktop

private final class TestSink: PCMSink, @unchecked Sendable {
    let format = PCMFormat()
    var isRunning: Bool { true }
    private let condition = NSCondition()
    private var finished = false
    func start(render: @escaping PCMRenderBlock) throws {}
    let pauseError: PCMSinkError?
    init(pauseError: PCMSinkError? = nil) { self.pauseError = pauseError }
    func pause() throws {
        if let pauseError { throw pauseError }
    }
    func resume() throws {}
    func stop() {
        condition.lock()
        finished = true
        condition.broadcast()
        condition.unlock()
    }
    func waitUntilFinished() -> PCMSinkFinishReason {
        condition.lock()
        defer { condition.unlock() }
        while !finished { condition.wait() }
        return .stopped
    }
}

final class DesktopPlaybackAndCollectionTests: XCTestCase {
    func testExplicitEmptyPersonalTargetNeverFallsBackToPlayingTrack() throws {
        let current = ListeningPersonalReference(libraryID: "library", trackID: "Tune.sid", md5: "hash", subtune: 0)
        for reference in ["{}", "null"] {
            let json = Data(#"{"op":"endTime","value":"60","reference":\#(reference)}"#.utf8)
            let message = try JSONDecoder().decode(DesktopCommand.self, from: json)
            guard case let .endTime(target, _, _) = message else { return XCTFail("Wrong command") }
            XCTAssertNil(target.resolve(current: current))
        }
    }

    private func sid(_ marker: UInt8 = 0) -> Data {
        SIDFixtureBuilder.psid(songs: 2, program: [0x60, 0x60, marker])
    }
    @MainActor private func fixture(pauseError: PCMSinkError? = nil) async throws -> (URL, DesktopEngine) {
        let area = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: area, withIntermediateDirectories: true)
        let a = area.appendingPathComponent("A.sid"), b = area.appendingPathComponent("B.sid")
        try sid().write(to: a)
        try sid(1).write(to: b)
        let audio = DesktopAudio(makeSink: { _ in TestSink(pauseError: pauseError) })
        let engine = DesktopEngine(support: area.appendingPathComponent("support"), root: area.path, audio: audio)
        engine.suppressStartupAutoplay = true
        await engine.listening.ready()
        await engine.history.ready()
        await engine.playback.ready()
        _ = engine.playlist.append([a, b], root: area)
        await engine.start()
        await engine.scanTask?.value
        engine.ticker?.cancel()
        engine.ticker = nil
        engine.metadata.cancel(clear: true)
        return (area, engine)
    }
    @MainActor func testCollectionResumeHonorsLaterStopAndPause() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        try engine.load(0, autoplay: true)
        XCTAssertTrue(try engine.pauseForCollection())
        _ = await engine.handle(.stop)
        engine.resumeAfterCollection()
        XCTAssertEqual(engine.audio.state, "Stopped")
        try engine.audio.play()
        XCTAssertTrue(try engine.pauseForCollection())
        _ = await engine.handle(.pause)
        engine.resumeAfterCollection()
        XCTAssertEqual(engine.audio.state, "Paused")
        try engine.audio.play()
        XCTAssertTrue(try engine.pauseForCollection())
        engine.resumeAfterCollection()
        XCTAssertEqual(engine.audio.state, "Playing")
        await engine.shutdown()
    }
    @MainActor func testSelectionCommandsSurviveClearingPublishedLibrary() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        let snapshot = engine.librarySnapshot()
        XCTAssertEqual(snapshot.visible, 2)
        let row = try XCTUnwrap(snapshot.rows.first)
        guard case let .track(id, name, _, _, _, _, _, detail) = row else {
            return XCTFail("Expected a track row")
        }
        XCTAssertEqual(id, "A.sid")
        XCTAssertEqual(name, "A")
        let expectedAuthor = CoreLocalization.languageCode == "de" ? "Autor unbekannt" : "Unknown author"
        XCTAssertEqual(detail, "\(name) · \(expectedAuthor)")
        _ = await engine.handle(.clear)
        _ = await engine.handle(.queueSelection)
        XCTAssertNil(engine.listening.queue?.current)
        _ = await engine.handle(.createList(name: "Cleared selection", trackID: nil, empty: false))
        XCTAssertEqual(engine.listening.activeLists.first?.entries, [])
        _ = await engine.handle(.exportPrepare(scope: "selection"))
        await engine.exporter.waitForPreparation()
        XCTAssertTrue(engine.exporter.items.isEmpty)
        await engine.shutdown()
    }
    @MainActor func testPublishedSelectionKeepsTrackIdentityAfterReordering() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        engine.favorites.toggle("B.sid")
        _ = await engine.handle(.library(query: "", favoritesOnly: true))
        XCTAssertEqual(engine.visibleTrackIDs, ["B.sid"])
        engine.playlist = Playlist(tracks: engine.playlist.tracks.reversed())
        _ = await engine.handle(.queueSelection)
        XCTAssertEqual(engine.currentTrack?.id, "B.sid")
        await engine.shutdown()
    }

    @MainActor func testMediaNavigationLeavesSingleEntryAtItsPosition() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        try engine.load(0, autoplay: false)
        let entry = ListeningEntry(trackID: "A.sid")
        engine.listening.setQueue(.init(libraryID: engine.libraryID, name: "One", entries: [entry]))
        try await engine.audio.seek(42)
        _ = await engine.handle(.mediaNavigate(previous: false))
        _ = await engine.handle(.mediaNavigate(previous: true))
        XCTAssertEqual(engine.audio.elapsed, 42)
        XCTAssertEqual(engine.audio.state, "Stopped")
        XCTAssertEqual(engine.listening.queue?.current, entry)
        await engine.shutdown()
    }

    @MainActor func testRootChangeDropsPendingURLAndRejectsOldReferenceWithSamePath() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        let oldReference = try XCTUnwrap(engine.reference)
        let other = oldReference.trackID == "A.sid" ? "B.sid" : "A.sid"
        let newRoot = area.appendingPathComponent("new-root")
        try FileManager.default.createDirectory(at: newRoot, withIntermediateDirectories: true)
        try sid(2).write(to: newRoot.appendingPathComponent(oldReference.trackID))
        try sid(3).write(to: newRoot.appendingPathComponent(other))
        try sid(4).write(to: newRoot.appendingPathComponent("Late.sid"))
        engine.rescan()
        _ = await engine.handle(.remote(url: "vicioussid://track?path=Late.sid"))
        XCTAssertEqual(engine.pendingRemoteTrack?.id, "Late.sid")
        _ = await engine.handle(.settings(settings: ["root": .text(newRoot.path)]))
        await engine.scanTask?.value
        XCTAssertNil(engine.pendingRemoteTrack)
        XCTAssertNil(engine.currentTrack)
        _ = await engine.handle(.playReference(reference: oldReference, position: 0))
        XCTAssertNil(engine.currentTrack)
        XCTAssertNotNil(engine.errorMessage)

        try engine.load(0, autoplay: false)
        let newReference = try XCTUnwrap(engine.reference)
        _ = await engine.handle(.playReference(reference: newReference, position: 1))
        XCTAssertEqual(engine.reference, newReference)
        XCTAssertEqual(engine.audio.state, "Playing")
        await engine.shutdown()
    }

    @MainActor func testReplacementScanFinishesInitialSessionRestore() async throws {
        let area = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: area) }
        try FileManager.default.createDirectory(at: area, withIntermediateDirectories: true)
        try sid().write(to: area.appendingPathComponent("A.sid"))
        let support = area.appendingPathComponent("support")
        let engine = DesktopEngine(
            support: support, root: area.path, audio: DesktopAudio(makeSink: { _ in TestSink() }))
        engine.suppressStartupAutoplay = true
        await engine.start()
        _ = await engine.handle(.rescan)
        await engine.scanTask?.value
        XCTAssertTrue(engine.initialRestoreComplete)
        XCTAssertEqual(engine.currentTrack?.id, "A.sid")
        await engine.shutdown()
        XCTAssertEqual(engine.settings["lastTrack"]?.string, "A.sid")
    }

    @MainActor func testCollectionApplyReportsPauseFailureBeforeWriting() async throws {
        let pauseError = PCMSinkError.invalidState("Test: Audio konnte nicht pausieren.")
        let (area, engine) = try await fixture(pauseError: pauseError)
        defer { try? FileManager.default.removeItem(at: area) }
        try engine.load(0, autoplay: true)
        let reference = try XCTUnwrap(engine.reference)
        var document = PersonalCollectionDocument(name: "Import fixture")
        document.notes = [
            .init(
                reference: .init(path: reference.trackID, md5: reference.md5, subtune: reference.subtune),
                text: "Notiz aus dem Import")
        ]
        let file = area.appendingPathComponent("collection.json")
        try PersonalCollectionCodec.encode(document).write(to: file)
        await engine.collection.readImport(from: file)
        XCTAssertTrue(engine.collection.canApply)
        await engine.collection.apply()
        XCTAssertEqual(engine.collection.error, pauseError.localizedDescription)
        XCTAssertNil(engine.collection.completion)
        XCTAssertTrue(engine.history.document.notes.isEmpty)
        XCTAssertEqual(engine.audio.state, "Playing")
        await engine.shutdown()
    }

    @MainActor func testInitialTrackKeepsQueueOrderDuplicatesAndSubtune() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        let a = engine.playlist.tracks[0].id, b = engine.playlist.tracks[1].id
        let queue = ListeningQueue(
            libraryID: engine.libraryID, name: "Saved order", kind: .savedList,
            entries: [.init(trackID: b, subtune: 1), .init(trackID: a), .init(trackID: b)])
        engine.listening.setQueue(queue)
        await engine.startInitialTrack(id: a, subtune: 0, position: 0)
        XCTAssertEqual(engine.listening.queue, queue)
        XCTAssertEqual(engine.currentTrack?.id, b)
        XCTAssertEqual(engine.audio.subtune, 1)
        await engine.shutdown()
    }
    @MainActor func testStartupWithPersistedQueueRespectsShuffleAndPosition() async throws {
        // Gleicher Titel in allen regulären Einträgen: kein Zufallsergebnis kann
        // den alten Positions-Restore verdecken. Explizite Subtunes bleiben gültig.
        for shuffle in [false, true] {
            for explicitSubtune: Int? in [nil, 1] {
                let area = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: area) }
                let root = area.appendingPathComponent("library")
                let support = area.appendingPathComponent("support")
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
                try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
                try sid().write(to: root.appendingPathComponent("A.sid"))
                try sid(1).write(to: root.appendingPathComponent("B.sid"))
                var queue = ListeningQueue(
                    libraryID: MusicLibrary.indexFileName(forRoot: root),
                    name: "Saved duplicates", kind: .savedList,
                    entries: [
                        .init(trackID: "A.sid", subtune: explicitSubtune),
                        .init(trackID: "A.sid", subtune: explicitSubtune),
                    ], startingAt: 1,
                    shuffled: shuffle)
                queue.enqueueNext(.init(trackID: "B.sid"))
                let store = ListeningLibraryStore(
                    fileURL: support.appendingPathComponent(ListeningLibraryStore.fileName))
                try store.save(.init(queue: queue))
                try JSONSerialization.data(withJSONObject: [
                    "version": 1, "shuffle": shuffle,
                    "lastTrack": "A.sid", "lastSubtune": 1, "lastPosition": 42.0,
                ])
                .write(to: support.appendingPathComponent("desktop-settings.json"))
                let engine = DesktopEngine(
                    support: support, root: root.path,
                    audio: DesktopAudio(makeSink: { _ in TestSink() }))
                engine.suppressStartupAutoplay = true
                await engine.start()
                await engine.scanTask?.value
                engine.ticker?.cancel()
                engine.metadata.cancel(clear: true)
                XCTAssertTrue(engine.initialRestoreComplete)
                XCTAssertNil(engine.errorMessage)
                XCTAssertEqual(engine.currentTrack?.id, "A.sid")
                XCTAssertEqual(engine.audio.elapsed, shuffle ? 0 : 42)
                XCTAssertEqual(engine.audio.subtune, explicitSubtune ?? (shuffle ? 0 : 1))
                let started = try XCTUnwrap(engine.listening.queue)
                if shuffle {
                    XCTAssertTrue(started.shuffled)
                    XCTAssertEqual(started.currentIndex, 0)
                    XCTAssertTrue(started.oneShotIDs.isEmpty)
                    XCTAssertEqual(
                        Set(started.items.map(\.id)),
                        Set(queue.items.filter { !queue.oneShotIDs.contains($0.id) }.map(\.id)))
                    XCTAssertEqual(started.name, queue.name)
                    XCTAssertEqual(started.kind, queue.kind)
                } else {
                    XCTAssertEqual(started, queue)
                }
                await engine.shutdown()
                XCTAssertEqual(try store.load().queue, started)
            }
        }
    }
    @MainActor func testCapturedPersonalTargetsSurviveTrackChange() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        try engine.load(0, autoplay: false)
        let target = try XCTUnwrap(engine.reference)
        try engine.load(1, autoplay: false)
        _ = await engine.handle(.endTime(target: .explicit(target), title: "Captured", value: "42"))
        _ = await engine.handle(.noteReference(reference: target, text: "Captured note"))
        _ = await engine.handle(.bookmark(target: .explicit(target), name: "Captured mark", position: 12.5))
        XCTAssertEqual(engine.playback.document.endTime(md5: target.md5, subtune: 0), 42)
        XCTAssertNil(engine.playback.document.endTime(md5: engine.md5, subtune: 0))
        XCTAssertEqual(engine.history.document.notes.first?.reference, target)
        XCTAssertEqual(engine.history.document.bookmarks.first?.reference, target)
        XCTAssertEqual(engine.history.document.bookmarks.first?.position, 12.5)
        await engine.shutdown()
    }
    @MainActor func testOpenedMetadataChangesPublicationSignature() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        _ = await engine.handle(.snapshot(includeVisuals: false))
        let previous = engine.lastLibrarySignature
        let tracks = engine.playlist.tracks
        engine.metadata.refreshOpenedFiles(tracks)
        for _ in 0..<500 where engine.metadata.records.isEmpty { try await Task.sleep(nanoseconds: 1_000_000) }
        XCTAssertFalse(engine.metadata.records.isEmpty)
        engine.lastLibraryPublication = 0
        _ = await engine.handle(.snapshot(includeVisuals: false))
        XCTAssertNotEqual(engine.lastLibrarySignature, previous)
        await engine.shutdown()
    }
    @MainActor func testDirectoryExportRenamesExistingTargetsBeforeStarting() async throws {
        let (area, engine) = try await fixture()
        defer { try? FileManager.default.removeItem(at: area) }
        try engine.load(0, autoplay: false)
        _ = await engine.handle(.exportPrepare(scope: "subtune"))
        await engine.exporter.waitForPreparation()
        engine.exporter.setDuration("0.05")
        let originalName = try XCTUnwrap(engine.exporter.items.first?.fileName)
        let folder = area.appendingPathComponent("exports")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = folder.appendingPathComponent(originalName)
        try Data("keep existing".utf8).write(to: original)
        _ = await engine.handle(.export(directory: folder.path))
        for _ in 0..<1000 where engine.exporter.state != .finished { try await Task.sleep(nanoseconds: 1_000_000) }
        XCTAssertEqual(engine.exporter.state, .finished)
        XCTAssertNil(engine.exporter.error)
        let exportedName = try XCTUnwrap(engine.exporter.items.first?.fileName)
        XCTAssertNotEqual(exportedName, originalName)
        XCTAssertEqual(try Data(contentsOf: original), Data("keep existing".utf8))
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(exportedName)).prefix(4), Data("RIFF".utf8))
        await engine.shutdown()
    }
    @MainActor func testCancelledLoopPreparationDoesNotStrandSeek() async throws {
        let audio = DesktopAudio(makeSink: { _ in TestSink() })
        audio.load(try SidParser.parse(data: sid()))
        try audio.play()
        audio.loop.setStart(0, duration: 60)
        audio.loop.setEnd(30, duration: 60)
        audio.loop.setEnabled(true)
        // Der Worker kann schon vor dem nächsten Timer-Tick fertig sein.
        // Direkt nach dem Start abbrechen, unabhängig von der Auflösung der Uhr.
        var cancelled = false
        audio.onLoopPreparationStarted = { [unowned audio] in
            XCTAssertTrue(audio.isPreparingLoop)
            audio.loop.clear()
            audio.cancelLoopPreparation()
            cancelled = true
        }
        try await audio.seek(0.1)
        XCTAssertTrue(cancelled)
        XCTAssertFalse(audio.isSeeking)
        XCTAssertEqual(audio.state, "Playing")
        audio.stop()
    }
}
