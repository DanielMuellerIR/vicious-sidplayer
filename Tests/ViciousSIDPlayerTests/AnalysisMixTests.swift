import XCTest
import ViciousSIDTestSupport
@testable import ViciousSIDPlayerCore

final class AnalysisMixTests: XCTestCase {
    func testSolosUniteWithoutOverwritingChannelOrChipMutes() {
        var mix = AnalysisMix()
        mix.toggleChannelMuted(1)
        mix.toggleSolo(0)
        mix.toggleSolo(4)
        XCTAssertEqual(
            mix.effectiveMuted(activeChips: [0, 1]), [false, true, true, true, false, true, true, true, true])
        mix.toggleChipMuted(1)
        XCTAssertTrue(mix.effectiveMuted(activeChips: [0, 1])[4])
        mix.clearSolos()
        XCTAssertEqual(mix.channelMuted, [false, true, false, false, false, false, false, false, false])
        XCTAssertTrue(mix.chipMuted[1])
        mix.toggleChipMuted(1)
        XCTAssertFalse(mix.effectiveMuted(activeChips: [0, 1])[4])
    }

    func testInvisibleSolosAndSparseChipsUseActualActiveSlots() {
        var mix = AnalysisMix()
        mix.toggleSolo(7)
        XCTAssertEqual(Array(mix.effectiveMuted(activeChips: [0]).prefix(3)), [false, false, false])
        XCTAssertEqual(
            mix.effectiveMuted(activeChips: [0, 2]), [true, true, true, true, true, true, true, false, true])
        mix.toggleChannelMuted(7)
        XCTAssertTrue(mix.effectiveMuted(activeChips: [0, 2]).allSatisfy { $0 })
    }

    func testLegacyVoiceMuteIsGlobalAndInvalidIndicesDoNotChangeState() {
        var mix = AnalysisMix()
        mix.setVoiceMuted(2, muted: true)
        XCTAssertEqual(mix.channelMuted, [false, false, true, false, false, true, false, false, true])
        let original = mix
        for index in [-1, 9, Int.max] {
            mix.toggleChannelMuted(index)
            mix.toggleSolo(index)
        }
        for index in [-1, 3, Int.max] {
            mix.toggleChipMuted(index)
            mix.setVoiceMuted(index, muted: false)
        }
        XCTAssertEqual(mix, original)
    }

    private func syntheticSID(chips: Int, filtered: Bool = false, changingRouting: Bool = false) throws -> SidFileData {
        var code: [UInt8] = []
        func store(_ value: UInt8, _ address: Int) {
            code += [0xA9, value, 0x8D, UInt8(address & 255), UInt8(address >> 8)]
        }
        for chip in 0..<chips {
            let base = 0xD400 + chip * 0x20
            store(filtered ? 0x1F : 0x0F, base + 0x18)
            if filtered {
                store(0xF7, base + 0x17)
                store(0x20, base + 0x16)
            }
            for voice in 0..<3 {
                let address = base + voice * 7
                store(UInt8(37 + voice), address)
                store(UInt8(0x10 + (chip * 3 + voice) * 3), address + 1)
                store(0, address + 5)
                store(0xF0, address + 6)
                store(0x21, address + 4)
            }
        }
        code.append(0x60)
        let playOffset = changingRouting ? code.count : code.count - 1
        if changingRouting {
            for chip in 0..<chips {
                let address = 0xD417 + chip * 0x20
                code += [
                    0xAD, UInt8(address & 255), UInt8(address >> 8), 0x49, 7,
                    0x8D, UInt8(address & 255), UInt8(address >> 8),
                ]
            }
            code.append(0x60)
        }
        var data = SIDFixtureBuilder.psid(
            version: UInt16(chips + 1), playAddress: UInt16(0x1000 + playOffset),
            flags: 0x194, program: code)
        if chips > 1 { data[0x7a] = 0x42 }
        if chips > 2 { data[0x7b] = 0x44 }
        return try SidParser.parse(data: data)
    }

    private func processor(_ file: SidFileData) -> ViciousProcessor {
        let p = ViciousProcessor(sampleRate: 44100)
        _ = p.loadSID(sidFile: file)
        p.initSubtune(sub: 0)
        return p
    }

    func testIndependentChannelMuteRemovesOnlyItsStereoContributionAndUnmuteKeepsState() throws {
        for chips in [2, 3] {
            let file = try syntheticSID(chips: chips)
            let full = processor(file), muted = processor(file), isolated = processor(file)
            muted.setChannelMuted(channel: 3, muted: true)
            var mask = [Bool](repeating: true, count: 9)
            mask[3] = false
            XCTAssertTrue(isolated.setMutedChannels(mask))
            for _ in 0..<2048 {
                _ = full.playStereo()
                _ = muted.playStereo()
                _ = isolated.playStereo()
            }
            var peak = 0.0
            for _ in 0..<512 {
                let a = full.playStereo(), b = muted.playStereo(), c = isolated.playStereo()
                peak = max(peak, abs(c.left), abs(c.right))
                XCTAssertEqual(a.left - b.left, c.left, accuracy: 1e-12)
                XCTAssertEqual(a.right - b.right, c.right, accuracy: 1e-12)
            }
            XCTAssertGreaterThan(peak, 0.001)
            XCTAssertFalse(muted.setMutedChannels([false]))
            muted.setChannelMuted(channel: 3, muted: false)
            for _ in 0..<512 {
                let a = full.playStereo(), b = muted.playStereo()
                XCTAssertEqual(a.left, b.left)
                XCTAssertEqual(a.right, b.right)
            }
            XCTAssertEqual(full.getChannelsData().playtime, muted.getChannelsData().playtime)
        }
    }

    func testAllChipVisualsKeepTheirOwnRegistersAndTheFirstChipBufferAPI() throws {
        let p = processor(try syntheticSID(chips: 3))
        for _ in 0..<2048 { _ = p.playStereo() }
        let visuals = p.getChannelsData(), buffer = RealtimeVisualsBuffer()
        buffer.write(visuals)
        for chip in 0..<3 {
            let data = buffer.readVisuals().chip(chip)
            XCTAssertEqual(data.frequencies.0, 37 + (0x10 + chip * 9) * 256)
            XCTAssertGreaterThan(data.envelopes.0, 0)
            XCTAssertEqual(data.gates.2, 1)
        }
        XCTAssertEqual(buffer.read().frequencies.0, visuals.frequencies.0)
        buffer.updatePlaytime(42.125)
        XCTAssertEqual(buffer.read().playtime, 42.125)
        XCTAssertEqual(buffer.readVisuals().chip(2).frequencies.0, visuals.chip(2).frequencies.0)
        XCTAssertEqual(visuals.chip(-1).frequencies.0, 0)
        XCTAssertEqual(processor(try syntheticSID(chips: 1)).getChannelsData().chip(1).frequencies.0, 0)
    }

    func testFilteredMuteDoesNotChangeTheStateAfterUnmuting() throws {
        for chips in [1, 2, 3] {
            for model in [6581, 8580] {
                let file = try syntheticSID(chips: chips, filtered: true)
                let reference = processor(file), muted = processor(file)
                reference.setModelOverride(Double(model))
                muted.setModelOverride(Double(model))
                for _ in 0..<2048 {
                    _ = reference.playStereo()
                    _ = muted.playStereo()
                }
                muted.setChannelMuted(channel: chips * 3 - 1, muted: true)
                for _ in 0..<1024 {
                    _ = reference.playStereo()
                    _ = muted.playStereo()
                }
                muted.setChannelMuted(channel: chips * 3 - 1, muted: false)
                var difference = 0.0
                for _ in 0..<128 {
                    let a = reference.playStereo(), b = muted.playStereo()
                    difference = max(difference, abs(a.left - b.left), abs(a.right - b.right))
                }
                XCTAssertEqual(difference, 0, "\(chips) SID, Modell \(model)")
            }
        }
    }

    func testFilteredContributionsStayIndependentAcrossRoutingMuteAndBypass() throws {
        for model in [6581, 8580] {
            let file = try syntheticSID(chips: 3, filtered: true, changingRouting: true)
            let full = processor(file), muted = processor(file), isolated = processor(file)
            for p in [full, muted, isolated] { p.setModelOverride(Double(model)) }
            for _ in 0..<2048 {
                _ = full.playStereo()
                _ = muted.playStereo()
                _ = isolated.playStereo()
            }
            muted.setChannelMuted(channel: 4, muted: true)
            var solo = [Bool](repeating: true, count: 9)
            solo[4] = false
            isolated.setMutedChannels(solo)
            for _ in 0..<2048 {
                let a = full.playStereo(), b = muted.playStereo(), c = isolated.playStereo()
                XCTAssertEqual(a.left - b.left, c.left, accuracy: 1e-12)
                XCTAssertEqual(a.right - b.right, c.right, accuracy: 1e-12)
            }
            muted.setMutedChannels([Bool](repeating: true, count: 9))
            muted.setFilterEnabled(false)
            for _ in 0..<1024 {
                _ = full.playStereo()
                let sample = muted.playStereo()
                XCTAssertEqual(sample.left, 0)
                XCTAssertEqual(sample.right, 0)
            }
            muted.setMutedChannels([Bool](repeating: false, count: 9))
            muted.setFilterEnabled(true)
            for _ in 0..<128 {
                let a = full.playStereo(), b = muted.playStereo()
                XCTAssertEqual(a.left, b.left)
                XCTAssertEqual(a.right, b.right)
            }
        }
    }

    #if canImport(AVFoundation)
        @MainActor
        func testRealtimeStereoPCMMatchesSampleRenderingThroughControlsLoopAndSeek() throws {
            let file = try syntheticSID(chips: 3, filtered: true, changingRouting: true)
            let rate = 8_000.0
            let unmuted = [Bool](repeating: false, count: 9)
            let initialMix = RealtimeSIDRender.Mix(model: nil, muted: unmuted, filterEnabled: true)
            let engine = try ViciousCoordinator.prepareSeekEngine(
                sid: file, subtune: 0, sampleRate: rate,
                clockMode: .pal, mix: initialMix, seconds: 0)
            var controls = RealtimeSIDRender.Controls(
                processor: RealtimeSIDProcessor(engine: engine, clockMode: .pal),
                mix: initialMix,
                fade: PlaybackFadeEnvelope()
            )
            let render = RealtimeSIDRender(sampleRate: rate, controls: controls)
            let reference = ViciousProcessor(sampleRate: rate, clockMode: .pal)
            _ = reference.loadSID(sidFile: file)
            reference.initSubtune(sub: 0)

            let frames = 64
            var left = [Float](repeating: 0, count: frames)
            var right = left
            func compare(blocks: Int, file: StaticString = #filePath, line: UInt = #line) {
                for _ in 0..<blocks {
                    left.withUnsafeMutableBufferPointer { left in
                        right.withUnsafeMutableBufferPointer { right in
                            render.render(left: left.baseAddress!, right: right.baseAddress!, frameCount: frames)
                        }
                    }
                    let expected = (0..<frames).map { _ in reference.playStereo() }
                    XCTAssertEqual(left, expected.map { Float($0.left) }, file: file, line: line)
                    XCTAssertEqual(right, expected.map { Float($0.right) }, file: file, line: line)
                }
            }

            compare(blocks: 10)
            XCTAssertNotEqual(left, right)
            XCTAssertGreaterThan(left.map(abs).max() ?? 0, 0.001)

            var muted = unmuted
            muted[4] = true
            controls.mix = RealtimeSIDRender.Mix(model: 6581, muted: muted, filterEnabled: false)
            controls.fade = PlaybackFadeEnvelope(songEnd: 0.22, seconds: 0.1)
            controls.fadeVersion += 1
            render.publish(controls)
            reference.setModelOverride(6581)
            reference.setMutedChannels(muted)
            reference.setFilterEnabled(false)
            reference.setFadeEnvelope(controls.fade)
            compare(blocks: 12)

            let loop = try ViciousProcessor.prepareLoop(
                sid: file, subtune: 0, sampleRate: rate,
                range: 0.03...0.29, model: 6581, muted: muted, filterEnabled: false, clockMode: .pal)
            controls.loop = loop
            controls.fade = PlaybackFadeEnvelope(songEnd: 0.22, timerEnd: 0.49, seconds: 0.1)
            controls.fadeVersion += 1
            render.publish(controls)
            XCTAssertTrue(reference.installLoop(loop))
            reference.setFadeEnvelope(controls.fade)
            compare(blocks: 17)
            XCTAssertLessThan(reference.getChannelsData().playtime, 0.1)
            compare(blocks: 30)
            XCTAssertTrue(left.allSatisfy { $0 == 0 })
            XCTAssertTrue(right.allSatisfy { $0 == 0 })

            let sought = try ViciousCoordinator.prepareSeekEngine(
                sid: file, subtune: 0, sampleRate: rate,
                clockMode: .pal, mix: controls.mix, seconds: 0.2)
            controls.processor = RealtimeSIDProcessor(engine: sought, clockMode: .pal)
            controls.processorVersion += 1
            controls.loop = nil
            controls.fade = PlaybackFadeEnvelope()
            controls.fadeVersion += 1
            render.publish(controls)
            reference.disableLoop()
            reference.seek(seconds: 0.2)
            reference.setFadeEnvelope(controls.fade)
            compare(blocks: 1)
            let visuals = render.currentVisuals()
            XCTAssertEqual(visuals.processorVersion, controls.processorVersion)
            XCTAssertEqual(visuals.value.playtime, reference.getChannelsData().playtime)
            for chip in 0..<3 {
                XCTAssertEqual(visuals.value.chip(chip).registers, reference.getChannelsData().chip(chip).registers)
            }
            compare(blocks: 4)
            XCTAssertGreaterThan(left.map(abs).max() ?? 0, 0.001)
        }

        func testRealtimeHandoffRemainsCoherentWithConcurrentPublication() {
            struct Snapshot: Sendable {
                let version: Int
                let square: Int
            }
            let buffer = RealtimeTripleBuffer(Snapshot(version: 0, square: 0))
            let lastVersion = 40_000
            DispatchQueue.concurrentPerform(iterations: 2) { role in
                if role == 0 {
                    for version in 1...lastVersion {
                        buffer.write(Snapshot(version: version, square: version * version))
                    }
                } else {
                    let deadline = ContinuousClock.now + .seconds(5)
                    var previous = 0
                    while previous < lastVersion && ContinuousClock.now < deadline {
                        let snapshot = buffer.read()
                        if snapshot.version < previous || snapshot.square != snapshot.version * snapshot.version {
                            XCTFail("Inkonsistenter Echtzeit-Snapshot")
                            return
                        }
                        previous = snapshot.version
                    }
                    XCTAssertEqual(previous, lastVersion)
                }
            }
        }

        func testSeekWorkerKeepsTheFullFilteredNineChannelMask() throws {
            let file = try syntheticSID(chips: 3, filtered: true)
            var mix = AnalysisMix()
            mix.toggleSolo(4)
            let mask = mix.effectiveMuted(activeChips: [0, 1, 2])
            for model in [6581, 8580] {
                let continuous = processor(file)
                continuous.setModelOverride(Double(model))
                continuous.setMutedChannels(mask)
                continuous.seek(seconds: 0.2)
                let renderMix = RealtimeSIDRender.Mix(model: model, muted: mask, filterEnabled: true)
                let prepared = try ViciousCoordinator.prepareSeekEngine(
                    sid: file, subtune: 0, sampleRate: 44100,
                    clockMode: .auto, mix: renderMix, seconds: 0.2)
                var peak = 0.0
                for _ in 0..<256 {
                    let a = continuous.playStereo(), b = prepared.playStereo()
                    peak = max(peak, abs(a.left), abs(a.right))
                    XCTAssertEqual(a.left, b.left)
                    XCTAssertEqual(a.right, b.right)
                }
                XCTAssertGreaterThan(peak, 0.001)
            }
        }

        @MainActor
        func testCoordinatorPreservesRequestedMutesAcrossChipChangesAndEngineRebuild() throws {
            let c = ViciousCoordinator()
            c.setSid(try syntheticSID(chips: 3))
            c.toggleChannelSolo(8)
            c.toggleChannelMuted(1)
            c.toggleChipMuted(1)
            let requested = c.analysisMix
            XCTAssertFalse(c.effectiveChannelMuted[8])
            XCTAssertEqual(c.activeSIDChips, [0, 1, 2])
            c.setModelOverride(8580)
            XCTAssertEqual(c.modelForChip(0), 8580)
            XCTAssertEqual(c.modelForChip(2), 8580)
            c.setModelOverride(nil)
            XCTAssertEqual(c.modelForChip(0), 6581)
            XCTAssertEqual(c.modelForChip(1), 8580)
            c.setSid(try syntheticSID(chips: 1))
            XCTAssertEqual(c.analysisMix, requested)
            XCTAssertEqual(Array(c.effectiveChannelMuted.prefix(3)), [false, true, false])
            c.rebuildAudioEngine()
            XCTAssertEqual(c.analysisMix, requested)
            XCTAssertFalse(c.isPlaying)
        }
    #endif
}
