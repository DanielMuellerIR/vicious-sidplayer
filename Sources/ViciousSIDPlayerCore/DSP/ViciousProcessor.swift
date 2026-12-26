import Foundation

public struct SidChipVisuals: Sendable {
    public let envelopes: (Float, Float, Float)
    public let frequencies: (Int, Int, Int)
    public let gates: (Int, Int, Int)
    public let waveforms: (Int, Int, Int)
    public let pulsewidths: (Float, Float, Float)
    public var registers = SIMD32<UInt8>(repeating: 0)
    public var baseAddress: UInt32 = 0

    public static let silent = SidChipVisuals(
        envelopes: (0, 0, 0), frequencies: (0, 0, 0),
        gates: (0, 0, 0), waveforms: (0, 0, 0), pulsewidths: (0.5, 0.5, 0.5))
}

public struct SidVisuals: Sendable {
    private let chips: (SidChipVisuals, SidChipVisuals, SidChipVisuals)
    public var playtime: Double
    public var envelopes: (Float, Float, Float) { chips.0.envelopes }
    public var frequencies: (Int, Int, Int) { chips.0.frequencies }
    public var gates: (Int, Int, Int) { chips.0.gates }
    public var waveforms: (Int, Int, Int) { chips.0.waveforms }
    public var pulsewidths: (Float, Float, Float) { chips.0.pulsewidths }

    init(chips: (SidChipVisuals, SidChipVisuals, SidChipVisuals), playtime: Double) {
        self.chips = chips
        self.playtime = playtime
    }
    public func chip(_ index: Int) -> SidChipVisuals {
        switch index {
        case 0: return chips.0
        case 1: return chips.1
        case 2: return chips.2
        default: return .silent
        }
    }
    public static let silent = SidVisuals(chips: (.silent, .silent, .silent), playtime: 0)
}

/// Synchronisierte Schnittstelle für Headless-Aufrufer, etwa CLI, Export und Tests.
/// Der Apple-Quellknoten besitzt eigenen DSP-Zustand und rendert ohne diese Sperre.
public final class ViciousProcessor: @unchecked Sendable {
    private let lock = NSLock()
    private let engine: SidEngineState
    public let sampleRate: Double

    public init(sampleRate: Double, clockMode: SidClockMode = .auto) {
        self.sampleRate = sampleRate
        self.engine = SidEngineState(sampleRate: sampleRate, clockMode: clockMode)
    }

    public struct LoadResult: Sendable {
        let metadata: SidMetadata
        let diagnostics: [String]
    }

    /// Beschreibt reparierbare Probleme beim Laden, ohne selbst auf stdout oder
    /// stderr zu schreiben. So entscheidet der jeweilige Aufrufer, wohin eine
    /// Diagnose gehoert (beim CLI immer stderr, bei GUI/Quick Look ins Log).
    public static func loadDiagnostics(for sidFile: SidFileData) -> [String] {
        let count = sidFile.binaryData.count
        let endAddr = Int(sidFile.loadAddr) + count
        guard endAddr > 0x10000 else { return [] }
        let dropped = endAddr - 0x10000
        return [
            String(
                format: CoreLocalization.string(
                    "SID-Ladeadresse $%04X + %lld Byte überschreitet das 64-KB-C64-RAM. Nicht geladen: %lld Byte."),
                UInt32(sidFile.loadAddr), Int64(count), Int64(dropped))
        ]
    }

    /// Dieselbe Grenze fuer Emulation, gepufferte Position und Anzeige.
    public static let maximumSeekSeconds = 1200.0

    public static func normalizedSeekSeconds(_ seconds: Double) -> Double {
        seconds.isFinite ? min(maximumSeekSeconds, max(0.0, seconds)) : 0.0
    }

    public func play() -> Double {
        lock.withLock { engine.play() }
    }

    public func playStereo() -> (left: Double, right: Double) {
        lock.withLock { engine.playStereo() }
    }

    public func loadSID(sidFile: SidFileData) -> LoadResult {
        lock.withLock { engine.loadSID(sidFile: sidFile) }
    }

    public func initSubtune(sub: Int) {
        lock.withLock { engine.initSubtune(sub: sub) }
    }

    public func setVolume(vol: Double) {
        lock.withLock { engine.setVolume(vol: vol) }
    }

    public func setFadeEnvelope(_ envelope: PlaybackFadeEnvelope) {
        lock.withLock { engine.setFadeEnvelope(envelope) }
    }

    public func setModelOverride(_ model: Double?) {
        lock.withLock { engine.setModelOverride(model) }
    }

    public func setVoiceMuted(voice: Int, muted: Bool) {
        lock.withLock { engine.setVoiceMuted(voice: voice, muted: muted) }
    }

    public func setChannelMuted(channel: Int, muted: Bool) {
        lock.withLock { engine.setChannelMuted(channel: channel, muted: muted) }
    }

    @discardableResult
    public func setMutedChannels(_ muted: [Bool]) -> Bool {
        lock.withLock { engine.setMutedChannels(muted) }
    }

    public func setFilterEnabled(_ enabled: Bool) {
        lock.withLock { engine.setFilterEnabled(enabled) }
    }

    public func seek(seconds: Double) {
        lock.withLock { engine.seek(seconds: seconds) }
    }

    public func seekCancellable(seconds: Double, cancellationCheck: () throws -> Void) throws {
        try lock.withLock {
            try engine.seekCancellable(seconds: seconds, cancellationCheck: cancellationCheck)
        }
    }

    public static func prepareLoop(
        sid: SidFileData, subtune: Int, sampleRate: Double,
        range: ClosedRange<Double>, model: Int? = nil,
        muted: [Bool] = Array(repeating: false, count: 9),
        filterEnabled: Bool = true, clockMode: SidClockMode = .auto,
        cancellationCheck: () throws -> Void = {}
    ) throws -> PreparedLoop {
        try SidEngineState.prepareLoop(
            sid: sid, subtune: subtune, sampleRate: sampleRate,
            range: range, model: model, muted: muted, filterEnabled: filterEnabled,
            clockMode: clockMode, cancellationCheck: cancellationCheck)
    }

    @discardableResult
    public func installLoop(_ loop: PreparedLoop) -> Bool {
        lock.withLock { engine.installLoop(loop) }
    }

    public func disableLoop() {
        lock.withLock { engine.disableLoop() }
    }

    public func getChannelsData() -> SidVisuals {
        lock.withLock { engine.getChannelsData() }
    }
}
