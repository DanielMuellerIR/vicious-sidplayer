import XCTest
import ViciousSIDTestSupport
@testable import ViciousSIDPlayerCore
@testable import ViciousSIDPlayer

final class PlaybackErrorIntegrationTests: XCTestCase {
    @MainActor
    func testFailedRestartAfterSeekUpdatesTheNowPlayingSnapshot() async throws {
        struct DeviceUnavailable: Error {}
        var failOnRestart = false
        let coordinator = ViciousCoordinator(startEngine: { _ in
            if failOnRestart { throw DeviceUnavailable() }
        })
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let music = directory.appendingPathComponent("Music")
        try FileManager.default.createDirectory(at: music, withIntermediateDirectories: true)
        try SIDFixtureBuilder.psid(title: "Test tone").write(to: music.appendingPathComponent("Test.sid"))
        let library = MusicLibrary(root: music, supportDirectory: directory.appendingPathComponent("Support"))
        _ = try library.refresh()
        let model = AppModel(defaults: defaults, listeningFileURL: nil, coordinator: coordinator)
        model.services = PlayerServices(library: library)
        model.applyLibrary(
            tracks: library.entries.map { .init(id: $0.id, name: $0.displayName, folderPath: $0.folderPath) },
            folderTree: MusicLibrary.folderTree(for: library.entries)
        )
        defer {
            coordinator.stop()
            model.stopPlaybackLoop()
            model.cancelLengthEstimate()
            model.services.nowPlaying.clear()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }

        XCTAssertTrue(model.loadTrack(id: "Test.sid", autoplay: true))
        XCTAssertTrue(coordinator.isPlaying)
        model.syncPlaybackLoop()
        model.updateNowPlaying(force: true)
        XCTAssertEqual(model.services.nowPlaying.lastSnapshot?.isPlaying, true)

        failOnRestart = true
        model.seek(to: 0.5)
        await awaitState(coordinator.$playbackError) { $0 != nil }

        XCTAssertEqual(coordinator.playbackError, .engineStart)
        XCTAssertEqual(model.services.nowPlaying.lastSnapshot?.isPlaying, false)
        XCTAssertEqual(model.services.nowPlaying.lastSnapshot?.isPaused, true)
        XCTAssertNil(model.services.playbackLoop)
        XCTAssertNotNil(model.errorMessage)
    }
}
