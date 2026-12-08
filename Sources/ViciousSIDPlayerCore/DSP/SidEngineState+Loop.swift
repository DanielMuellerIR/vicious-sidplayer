import Foundation

extension ViciousProcessor {
    /// Opaquer, unveränderlicher A-Zustand. Ausschließlich außerhalb des
    /// Audiocallbacks erstellen; die Ausgabe kopiert ihn in eigene feste Puffer.
    public struct PreparedLoop: Sendable {
        fileprivate let context: LoopContext
        fileprivate let state: LoopState
        fileprivate let endSample: UInt64

        @inline(__always)
        func restoreIfNeeded(in engine: SidEngineState, renderedSamples: UInt64) {
            if renderedSamples < state.renderedSamples || renderedSamples >= endSample {
                engine.restoreLoopState(state)
            }
        }
    }
    fileprivate struct LoopContext: Equatable, Sendable {
        let data: Data
        let rate: Double
        let clock: C64Clock
        let sub: Int
        let load: UInt16
        let initAddress: UInt16
        let play: UInt16
        let timers: [UInt8]
        let repeatedSpeedBits: Bool
        let addresses: [UInt32]
        let models: [Double]
        let muted: [Bool]
        let filter: Bool
    }
    fileprivate struct LoopState: Sendable {
        let memory: [UInt8]
        let PC: UInt16
        let A: UInt8
        let X: UInt8
        let Y: UInt8
        let SP: UInt8
        let IR: UInt8
        let addr: UInt32
        let ST: UInt8
        let cycles: Int
        let storadd: UInt32
        let SID_model: Double
        let finished: Bool
        let playtime: Double
        let renderedSamples: UInt64
        let frame_sampleperiod: Double
        let framecnt: Double
        let CPUtime: Double
        let pPC: UInt16
        let mix: Double
        let chipOut: [Double]
        let ADSRstate: [UInt8]
        let ratecnt: [Double]
        let envcnt: [Double]
        let expcnt: [Double]
        let prevSR: [UInt8]
        let phaseaccu: [Double]
        let prevaccu: [Double]
        let sourceMSBrise: [UInt8]
        let sourceMSB: [Double]
        let noise_LFSR: [UInt32]
        let prevwfout: [Double]
        let prevwavdata: [Double]
        let prevlowpass: [Double]
        let prevbandpass: [Double]
        let voiceLowpass: [Double]
        let voiceBandpass: [Double]
    }
}

extension SidEngineState {
    private func loopContext() -> ViciousProcessor.LoopContext {
        ViciousProcessor.LoopContext(
            data: loopFileData, rate: samplerate, clock: clock, sub: subtune,
            load: loadaddr, initAddress: initaddr, play: playaddf, timers: timermode,
            repeatedSpeedBits: repeatedSpeedBits,
            addresses: SID_address, models: preferred_SID_model, muted: voiceMuted, filter: filterEnabled)
    }
    static func prepareLoop(
        sid: SidFileData, subtune: Int, sampleRate: Double,
        range: ClosedRange<Double>, model: Int? = nil,
        muted: [Bool] = Array(repeating: false, count: 9),
        filterEnabled: Bool = true, clockMode: SidClockMode = .auto,
        cancellationCheck: () throws -> Void = {}
    ) throws -> ViciousProcessor.PreparedLoop {
        guard range.lowerBound.isFinite, range.upperBound.isFinite, range.lowerBound >= 0,
            range.lowerBound <= ViciousProcessor.maximumSeekSeconds, range.upperBound * sampleRate < Double(UInt64.max),
            range.upperBound - range.lowerBound >= PlaybackLoop.minimumSpan,
            sampleRate.isFinite, sampleRate > 0, muted.count == 9,
            floor(range.upperBound * sampleRate) > floor(range.lowerBound * sampleRate),
            (0..<sid.subtuneAmount).contains(subtune)
        else { throw PlaybackOptionError.invalidDuration }
        try cancellationCheck()
        let processor = SidEngineState(sampleRate: sampleRate, clockMode: clockMode)
        _ = processor.loadSID(sidFile: sid)
        processor.setModelOverride(model.map(Double.init))
        processor.setMutedChannels(muted)
        processor.setFilterEnabled(filterEnabled)
        processor.initSubtune(sub: subtune)
        try processor.seekCancellable(seconds: range.lowerBound, cancellationCheck: cancellationCheck)
        return processor.captureLoop(end: range.upperBound)
    }
    private func captureLoop(end: Double) -> ViciousProcessor.PreparedLoop {
        let state = ViciousProcessor.LoopState(
            memory: memory.snapshot(),
            PC: PC,
            A: A,
            X: X,
            Y: Y,
            SP: SP,
            IR: IR,
            addr: addr,
            ST: ST,
            cycles: cycles,
            storadd: storadd,
            SID_model: SID_model,
            finished: finished,
            playtime: playtime,
            renderedSamples: renderedSamples,
            frame_sampleperiod: frame_sampleperiod,
            framecnt: framecnt,
            CPUtime: CPUtime,
            pPC: pPC,
            mix: mix,
            chipOut: chipOut.withUnsafeBufferPointer { Array($0) },
            ADSRstate: ADSRstate.withUnsafeBufferPointer { Array($0) },
            ratecnt: ratecnt.withUnsafeBufferPointer { Array($0) },
            envcnt: envcnt.withUnsafeBufferPointer { Array($0) },
            expcnt: expcnt.withUnsafeBufferPointer { Array($0) },
            prevSR: prevSR.withUnsafeBufferPointer { Array($0) },
            phaseaccu: phaseaccu.withUnsafeBufferPointer { Array($0) },
            prevaccu: prevaccu.withUnsafeBufferPointer { Array($0) },
            sourceMSBrise: sourceMSBrise.withUnsafeBufferPointer { Array($0) },
            sourceMSB: sourceMSB.withUnsafeBufferPointer { Array($0) },
            noise_LFSR: noise_LFSR.withUnsafeBufferPointer { Array($0) },
            prevwfout: prevwfout.withUnsafeBufferPointer { Array($0) },
            prevwavdata: prevwavdata.withUnsafeBufferPointer { Array($0) },
            prevlowpass: prevlowpass.withUnsafeBufferPointer { Array($0) },
            prevbandpass: prevbandpass.withUnsafeBufferPointer { Array($0) },
            voiceLowpass: voiceLowpass.withUnsafeBufferPointer { Array($0) },
            voiceBandpass: voiceBandpass.withUnsafeBufferPointer { Array($0) })
        return ViciousProcessor.PreparedLoop(
            context: loopContext(), state: state, endSample: UInt64((end * samplerate).rounded(.down)))
    }
    @discardableResult
    func installLoop(_ loop: ViciousProcessor.PreparedLoop) -> Bool {
        guard loaded, initialized, loop.context == loopContext() else { return false }
        makeRenderBuffersUnique()
        preparedLoop = loop
        // In einer Schleife läuft nur der unabhängige Timer-Fade weiter.
        fadeEnvelope = PlaybackFadeEnvelope(timerEnd: fadeEnvelope.timerEnd, seconds: fadeEnvelope.seconds)
        return true
    }

    func makeRenderBuffersUnique() {
        // Auch noch nie benutzte (z. B. stille) Stimmen können Literalspeicher
        // teilen. Vor dem ersten Rücksprung jeden Zielpuffer ausdrücklich lösen.
        memory.detach()
        chipOut = chipOut.withUnsafeBufferPointer { Array($0) }
        ADSRstate = ADSRstate.withUnsafeBufferPointer { Array($0) }
        ratecnt = ratecnt.withUnsafeBufferPointer { Array($0) }
        envcnt = envcnt.withUnsafeBufferPointer { Array($0) }
        expcnt = expcnt.withUnsafeBufferPointer { Array($0) }
        prevSR = prevSR.withUnsafeBufferPointer { Array($0) }
        phaseaccu = phaseaccu.withUnsafeBufferPointer { Array($0) }
        prevaccu = prevaccu.withUnsafeBufferPointer { Array($0) }
        sourceMSBrise = sourceMSBrise.withUnsafeBufferPointer { Array($0) }
        sourceMSB = sourceMSB.withUnsafeBufferPointer { Array($0) }
        noise_LFSR = noise_LFSR.withUnsafeBufferPointer { Array($0) }
        prevwfout = prevwfout.withUnsafeBufferPointer { Array($0) }
        prevwavdata = prevwavdata.withUnsafeBufferPointer { Array($0) }
        prevlowpass = prevlowpass.withUnsafeBufferPointer { Array($0) }
        prevbandpass = prevbandpass.withUnsafeBufferPointer { Array($0) }
        voiceLowpass = voiceLowpass.withUnsafeBufferPointer { Array($0) }
        voiceBandpass = voiceBandpass.withUnsafeBufferPointer { Array($0) }
    }
    func disableLoop() {
        preparedLoop = nil
    }
    fileprivate func restoreLoopState(_ state: ViciousProcessor.LoopState) {
        memory.restore(state.memory)
        PC = state.PC
        A = state.A
        X = state.X
        Y = state.Y
        SP = state.SP
        IR = state.IR
        addr = state.addr
        ST = state.ST
        cycles = state.cycles
        storadd = state.storadd
        SID_model = state.SID_model
        finished = state.finished
        playtime = state.playtime
        renderedSamples = state.renderedSamples
        frame_sampleperiod = state.frame_sampleperiod
        framecnt = state.framecnt
        CPUtime = state.CPUtime
        pPC = state.pPC
        mix = state.mix
        copyLoopElements(&chipOut, state.chipOut)
        copyLoopElements(&ADSRstate, state.ADSRstate)
        copyLoopElements(&ratecnt, state.ratecnt)
        copyLoopElements(&envcnt, state.envcnt)
        copyLoopElements(&expcnt, state.expcnt)
        copyLoopElements(&prevSR, state.prevSR)
        copyLoopElements(&phaseaccu, state.phaseaccu)
        copyLoopElements(&prevaccu, state.prevaccu)
        copyLoopElements(&sourceMSBrise, state.sourceMSBrise)
        copyLoopElements(&sourceMSB, state.sourceMSB)
        copyLoopElements(&noise_LFSR, state.noise_LFSR)
        copyLoopElements(&prevwfout, state.prevwfout)
        copyLoopElements(&prevwavdata, state.prevwavdata)
        copyLoopElements(&prevlowpass, state.prevlowpass)
        copyLoopElements(&prevbandpass, state.prevbandpass)
        copyLoopElements(&voiceLowpass, state.voiceLowpass)
        copyLoopElements(&voiceBandpass, state.voiceBandpass)
    }
}
