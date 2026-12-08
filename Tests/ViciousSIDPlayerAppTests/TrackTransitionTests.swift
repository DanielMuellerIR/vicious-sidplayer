import Foundation
import XCTest
import ViciousSIDPlayerCore
import ViciousSIDTestSupport
@testable import ViciousSIDPlayerApp

final class TrackTransitionTests: XCTestCase {
    @MainActor
    func testReplacementKeepsItsOwnTransitionDeadline() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let urls = (0..<3).map { directory.appendingPathComponent("Track\($0).sid") }
        for url in urls { try SIDFixtureBuilder.psid().write(to: url) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: directory.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: directory.lastPathComponent) }

        let start = ContinuousClock.now
        var now = start
        let resolver = SongLengthResolver(
            cache: SongLengthCache(fileURL: directory.appendingPathComponent("lengths.json")))
        let model = MacAppModel(defaults: defaults, support: directory, lengthResolver: resolver, clockNow: { now })
        model.didFinishCollectionStartup = true
        _ = model.playlist.append(urls, root: directory)

        XCTAssertTrue(model.loadTrack(index: 0, autoplay: false))
        XCTAssertEqual(model.coordinator.trackName, "Track0")
        now = start.advanced(by: .milliseconds(200))
        let replacement = try XCTUnwrap(model.playlist.track(at: 1))
        model.perform(.track(id: replacement.id))
        XCTAssertEqual(model.coordinator.trackName, "Track1")

        now = start.advanced(by: .milliseconds(401))
        XCTAssertFalse(model.loadTrack(index: 2, autoplay: false))
        XCTAssertEqual(model.currentTrackIdx, 1)

        now = start.advanced(by: .milliseconds(601))
        XCTAssertTrue(model.loadTrack(index: 2, autoplay: false))
        XCTAssertEqual(model.coordinator.trackName, "Track2")
        model.cancelLengthEstimate()
    }

}
