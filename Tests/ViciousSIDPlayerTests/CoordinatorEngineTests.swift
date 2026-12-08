import XCTest
import ViciousSIDTestSupport
@testable import ViciousSIDPlayerCore

// Der Koordinator beruehrt echte Audioausgabe. Ohne AVFoundation fallen
// diese Tests weg; ohne nutzbares Audiogeraet ueberspringen sie den Lauf.
#if canImport(AVFoundation)
    import Combine

    final class CoordinatorEngineTests: XCTestCase {

        /// Eine gueltige, stumme PSID-Datei: Kopf nach Spezifikation, im Code nur
        /// zwei RTS. Ohne eigene Datei liesse sich der Koordinator gar nicht
        /// starten, und eine echte SID gehoert nicht ins Repo.
        private func silentSID() -> Data {
            SIDFixtureBuilder.psid(playAddress: 0x1003, flags: 0x10, program: [0x60, 0x00, 0x00, 0x60])
        }

        @MainActor
        private func waitForElapsed(_ seconds: Double, coordinator: ViciousCoordinator) async {
            let reached = expectation(description: "Spielzeit erreicht \(seconds) s")
            let observation = coordinator.$elapsedSeconds.filter { $0 >= seconds }.prefix(1).sink { _ in
                reached.fulfill()
            }
            defer { observation.cancel() }
            await fulfillment(of: [reached], timeout: 5)
        }

        @MainActor
        func testFilenameFallbackOnlyReplacesMissingHeaderTitles() throws {
            let coordinator = ViciousCoordinator()
            let empty = try SidParser.parse(data: silentSID())
            coordinator.setSid(empty, fallbackTitle: "BotB 35682")
            XCTAssertEqual(coordinator.trackName, "BotB 35682")
            coordinator.setSid(empty, fallbackTitle: "  ")
            XCTAssertEqual(coordinator.trackName, empty.metadata.title)
            var data = silentSID()
            data.replaceSubrange(22..<27, with: "Title".utf8)
            coordinator.setSid(try SidParser.parse(data: data), fallbackTitle: "Filename")
            XCTAssertEqual(coordinator.trackName, "Title")
        }

        @MainActor
        func testEngineStartFailureAllowsRetry() throws {
            struct StartFailure: Error {}
            var attempts = 0
            let coordinator = ViciousCoordinator { _ in
                attempts += 1
                if attempts == 1 { throw StartFailure() }
            }
            coordinator.setSid(try SidParser.parse(data: silentSID()))
            defer { coordinator.stop() }

            coordinator.play()
            XCTAssertEqual(coordinator.playbackError, .engineStart)
            XCTAssertFalse(coordinator.isPlaying)
            XCTAssertFalse(coordinator.isPaused)

            coordinator.play()
            XCTAssertNil(coordinator.playbackError)
            XCTAssertTrue(coordinator.isPlaying)
            XCTAssertEqual(attempts, 2)
        }

        @MainActor
        func testFailedRestartAfterSubtuneCancelsPendingSeekAndClearsPlayingState() throws {
            struct StartFailure: Error {}
            var shouldFail = false
            let coordinator = ViciousCoordinator { _ in
                if shouldFail { throw StartFailure() }
            }
            var data = silentSID()
            data[15] = 2
            coordinator.setSid(try SidParser.parse(data: data))
            coordinator.play()
            defer { coordinator.stop() }
            coordinator.seek(seconds: 30)
            XCTAssertTrue(coordinator.isPreparingSeek)
            shouldFail = true

            coordinator.setSubtune(sub: 1)
            XCTAssertFalse(coordinator.isPreparingSeek)
            XCTAssertEqual(coordinator.currentSubtune, 1)
            XCTAssertEqual(coordinator.elapsedSeconds, 0)
            XCTAssertEqual(coordinator.playbackError, .engineStart)
            XCTAssertFalse(coordinator.isPlaying)
            XCTAssertTrue(coordinator.isPaused)
        }

        @MainActor
        func testLongSeekKeepsMainActorFreeAndStopInvalidatesPreparation() async throws {
            let coordinator = ViciousCoordinator()
            coordinator.setSid(try SidParser.parse(data: silentSID()))
            coordinator.play()
            defer { coordinator.stop() }
            try XCTSkipUnless(coordinator.isPlaying, "Kein nutzbares Audiogeraet")
            let start = ContinuousClock.now
            coordinator.seek(seconds: 300)
            XCTAssertLessThan(start.duration(to: .now), .milliseconds(100))
            XCTAssertTrue(coordinator.isPreparingSeek)
            coordinator.seek(seconds: 1)
            let replacement = try XCTUnwrap(coordinator.seekTask)
            await replacement.value
            XCTAssertFalse(coordinator.isPreparingSeek)
            XCTAssertEqual(coordinator.elapsedSeconds, 1, accuracy: 0.2)
            coordinator.seek(seconds: 300)
            let cancelled = try XCTUnwrap(coordinator.seekTask)
            coordinator.stop()
            await cancelled.value
            XCTAssertTrue(cancelled.isCancelled)
            XCTAssertFalse(coordinator.isPreparingSeek)
            XCTAssertFalse(coordinator.isPlaying)
            XCTAssertEqual(coordinator.elapsedSeconds, 0)
        }

        @MainActor
        func testSeekWhileStoppedIsAppliedOnFirstPlay() async throws {
            var data = silentSID()
            data.replaceSubrange(0x7C..<data.count, with: [0x60, 0, 0, 0xEE, 0, 0xD4, 0x60])
            let coordinator = ViciousCoordinator { _ in }
            coordinator.setSid(try SidParser.parse(data: data))
            coordinator.seek(seconds: 0.75)
            XCTAssertFalse(coordinator.isPreparingSeek)
            XCTAssertFalse(coordinator.isPlaying)
            XCTAssertEqual(coordinator.elapsedSeconds, 0.75)

            coordinator.play()
            defer { coordinator.stop() }
            let preparation = try XCTUnwrap(coordinator.seekTask)
            await preparation.value
            XCTAssertFalse(coordinator.isPreparingSeek)
            XCTAssertTrue(coordinator.isPlaying)
            XCTAssertEqual(coordinator.elapsedSeconds, 0.75, accuracy: 0.001)
            XCTAssertEqual(coordinator.currentRegisters(chip: 0).frequencies.0, 38)
        }

        @MainActor
        func testSubtuneDuringClockPreparationUsesTheSelectedClock() async throws {
            var data = silentSID()
            data[15] = 2
            data.replaceSubrange(0x7C..<data.count, with: [0x60, 0, 0, 0xEE, 0, 0xD4, 0x60])
            let coordinator = ViciousCoordinator()
            coordinator.setSid(try SidParser.parse(data: data))
            coordinator.setVolume(0)
            coordinator.setUIUpdateInterval(0.01)
            coordinator.play()
            defer { coordinator.stop() }
            try XCTSkipUnless(coordinator.isPlaying, "Kein nutzbares Audiogeraet")
            coordinator.seek(seconds: 300)
            coordinator.setClockMode(.ntsc)
            coordinator.setSubtune(sub: 1)
            XCTAssertFalse(coordinator.isPreparingSeek)
            await waitForElapsed(1.5, coordinator: coordinator)
            let visuals = coordinator.currentVisuals()
            // Die Anzeigezeit ist auf Zehntelsekunden gedrosselt; der Registerpuffer
            // kann deshalb schon bis zu etwa 0,13 Sekunden weiter sein.
            XCTAssertEqual(Double(visuals.frequencies[0]), 60 * coordinator.elapsedSeconds, accuracy: 8)
            XCTAssertEqual(coordinator.currentSubtune, 1)
        }

        @MainActor
        func testSlowerUIRefreshKeepsEmulationRunningAndRecoversOnReturn() async throws {
            var data = silentSID()
            data.replaceSubrange(0x7C..<data.count, with: [0x60, 0, 0, 0xEE, 0, 0xD4, 0x60])
            let coordinator = ViciousCoordinator()
            coordinator.setSid(try SidParser.parse(data: data))
            coordinator.setVolume(0)
            coordinator.play()
            defer { coordinator.stop() }
            try XCTSkipUnless(coordinator.isPlaying, "Kein nutzbares Audiogeraet")
            await waitForElapsed(0.3, coordinator: coordinator)
            let before = coordinator.currentVisuals().frequencies[0]
            let elapsedBefore = coordinator.elapsedSeconds

            coordinator.setUIUpdateInterval(1)
            await waitForElapsed(elapsedBefore + 0.8, coordinator: coordinator)
            XCTAssertTrue(coordinator.isPlaying)
            XCTAssertGreaterThan(
                coordinator.currentVisuals().frequencies[0], before + 40,
                "Die Play-Routine muss unabhaengig vom UI-Timer weiterlaufen.")
            XCTAssertGreaterThan(coordinator.elapsedSeconds, elapsedBefore + 0.7)

            let elapsedHidden = coordinator.elapsedSeconds
            coordinator.setUIUpdateInterval(0.1)
            await waitForElapsed(elapsedHidden + 0.21, coordinator: coordinator)
            XCTAssertTrue(coordinator.isPlaying)
            XCTAssertGreaterThan(coordinator.elapsedSeconds, elapsedHidden + 0.2)
            XCTAssertFalse(coordinator.isPaused)
        }

        @MainActor
        func testPlaybackWorksAgainAfterTheAudioEngineWasRebuilt() throws {
            let coordinator = ViciousCoordinator()
            let file = try SidParser.parse(data: silentSID())
            coordinator.setSid(file)

            coordinator.play()
            try XCTSkipUnless(
                coordinator.isPlaying,
                "Kein nutzbares Audiogeraet — der Test sagt hier nichts aus.")

            // Das ist der Fall nach `mediaServicesWereReset`: Die alte Engine ist
            // tot, die App muss eine neue anlegen.
            coordinator.rebuildAudioEngine()
            XCTAssertEqual(coordinator.audioEngineGeneration, 1)
            XCTAssertFalse(coordinator.isPlaying, "Der Neuaufbau haelt an wie stop()")
            XCTAssertEqual(coordinator.elapsedSeconds, 0.0)

            coordinator.play()
            XCTAssertTrue(
                coordinator.isPlaying,
                "Mit der alten, ungueltigen Engine bliebe die App dauerhaft stumm")
            coordinator.stop()
        }

        @MainActor
        func testPauseFreezesRegistersAndResumeContinuesFromTheSameState() async throws {
            struct RegisterTimeout: Error {}
            var data = silentSID()
            data.replaceSubrange(0x7C..<data.count, with: [0x60, 0, 0, 0xEE, 0, 0xD4, 0x60])
            let coordinator = ViciousCoordinator()
            coordinator.setVolume(0)
            coordinator.setSid(try SidParser.parse(data: data))
            coordinator.play()
            defer { coordinator.stop() }
            try XCTSkipUnless(coordinator.isPlaying, "Kein nutzbares Audiogerät")

            func waitForRegisters(_ condition: (Int) -> Bool) async throws -> Int {
                // Das Oszilloskop liest Register direkt, ohne SwiftUI bei
                // jedem Audio-Stand zu benachrichtigen.
                let deadline = ContinuousClock.now + .seconds(3)
                while ContinuousClock.now < deadline {
                    let frequency = coordinator.currentRegisters(chip: 0).frequencies.0
                    if condition(frequency) { return frequency }
                    try await Task.sleep(for: .milliseconds(5))
                }
                throw RegisterTimeout()
            }

            _ = try await waitForRegisters { $0 >= 12 }
            coordinator.pause()
            let pausedFrequency = coordinator.currentRegisters(chip: 0).frequencies.0
            XCTAssertTrue(coordinator.isPaused)
            // Die Pause muss den Zustand über mehrere Audio-Puffer halten.
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(coordinator.currentRegisters(chip: 0).frequencies.0, pausedFrequency)

            coordinator.play()
            let resumed = try await waitForRegisters { $0 != pausedFrequency }
            XCTAssertGreaterThan(resumed, pausedFrequency)
            XCTAssertTrue(coordinator.isPlaying)
        }
    }
#endif
