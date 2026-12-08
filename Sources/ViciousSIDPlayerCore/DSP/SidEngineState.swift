import Foundation

/// Veränderlicher Zustand einer SID-Emulation. Genau ein Kontext besitzt ihn:
/// die synchronisierte Prozessorschnittstelle oder der Apple-Audiocallback.
final class SidEngineState {
    // Engine config and sample rate
    let samplerate: Double

    // C64 and SID Constants
    let clockMode: SidClockMode
    var clock: C64Clock = .pal
    private var usesCIATimer = false
    let SID_CHANNEL_AMOUNT: Int = 3
    let OUTPUT_SCALEDOWN: Double = 3145728  // 0x10000 * 3 * 16

    private let SIDamount_vol: [Double] = [0, 1, 0.6, 0.4]

    // Constants arrays
    let flagsw: [UInt8] = [0x01, 0x21, 0x04, 0x24, 0x00, 0x40, 0x08, 0x28]
    let branchflag: [UInt8] = [0x80, 0x40, 0x01, 0x02]
    let FILTSW: [UInt8] = [1, 2, 4, 1, 2, 4, 1, 2, 4]

    // SID chip bits
    let GATE_BITMASK: UInt8 = 0x01
    let SYNC_BITMASK: UInt8 = 0x02
    let RING_BITMASK: UInt8 = 0x04
    let TEST_BITMASK: UInt8 = 0x08
    let TRI_BITMASK: UInt8 = 0x10
    let SAW_BITMASK: UInt8 = 0x20
    let PULSE_BITMASK: UInt8 = 0x40
    let NOISE_BITMASK: UInt8 = 0x80
    let HOLDZERO_BITMASK: UInt8 = 0x10
    let DECAYSUSTAIN_BITMASK: UInt8 = 0x40
    let ATTACK_BITMASK: UInt8 = 0x80
    let LOWPASS_BITMASK: UInt8 = 0x10
    let BANDPASS_BITMASK: UInt8 = 0x20
    let HIGHPASS_BITMASK: UInt8 = 0x40
    let OFF3_BITMASK: UInt8 = 0x80

    // C64 RAM memory (64 KB)
    var memory = SafeMemory()
    private var loadedMemory = SafeMemory()

    // CPU Registers
    var PC: UInt16 = 0
    var A: UInt8 = 0
    var X: UInt8 = 0
    var Y: UInt8 = 0
    var SP: UInt8 = 0xFF
    var IR: UInt8 = 0
    var addr: UInt32 = 0
    var ST: UInt8 = 0x00  // status flags: N V - B D I Z C
    var cycles: Int = 0
    var storadd: UInt32 = 0

    // Emulation state
    var loadaddr: UInt16 = 0x1000
    var initaddr: UInt16 = 0x1000
    var playaddf: UInt16 = 0x1003
    private var playaddr: UInt16 = 0x1003
    var subtune: Int = 0
    private var subtune_amount: Int = 1
    var timermode = [UInt8](repeating: 0, count: 32)
    var repeatedSpeedBits = false
    var preferred_SID_model: [Double] = [8580.0, 8580.0, 8580.0]
    // Das in der SID-Datei bevorzugte Modell + optionaler Nutzer-Override
    // (nil = Auto = der Datei-Praeferenz folgen). PSID v3/v4 koennen fuer den
    // 2./3. Chip eigene Modelle angeben (0 = wie der erste Chip).
    private var filePreferredModel: Double = 8580.0
    private var filePreferredModel2: Double = 0.0
    private var filePreferredModel3: Double = 0.0
    private var modelOverride: Double? = nil
    var SID_model: Double = 8580.0
    var SID_address: [UInt32] = [0xD400, 0, 0]

    var loaded: Bool = false
    var initialized: Bool = false
    var finished: Bool = false
    var playtime: Double = 0.0
    var renderedSamples: UInt64 = 0
    // Transportzeit läuft über Schleifensprünge hinweg weiter. Nur sie steuert
    // die Timer-Fadefrist; die angezeigte Titelzeit springt nach A zurück.
    private var transportTime: Double = 0
    var preparedLoop: ViciousProcessor.PreparedLoop?
    var loopFileData = Data()
    var clk_ratio: Double = 0.0
    var frame_sampleperiod: Double = 0.0
    var framecnt: Double = 1.0
    private var volume: Double = 1.0
    var fadeEnvelope = PlaybackFadeEnvelope()
    var CPUtime: Double = 0.0
    var pPC: UInt16 = 0
    private var SIDamount: Int = 1
    var mix: Double = 0.0
    // Ausgang je SID-Chip aus synthesizeSample(loop: preparedLoop) — Basis fuer Mono- und
    // Stereo-Mix (play()/playStereo()).
    var chipOut = [Double](repeating: 0.0, count: 3)

    // SID channels voice states
    var ADSRstate = [UInt8](repeating: 0, count: 9)
    var ratecnt = [Double](repeating: 0.0, count: 9)
    var envcnt = [Double](repeating: 0.0, count: 9)
    var expcnt = [Double](repeating: 0.0, count: 9)
    var prevSR = [UInt8](repeating: 0, count: 9)
    var phaseaccu = [Double](repeating: 0.0, count: 9)
    var prevaccu = [Double](repeating: 0.0, count: 9)
    var sourceMSBrise = [UInt8](repeating: 0, count: 3)
    var sourceMSB = [Double](repeating: 0.0, count: 3)
    var noise_LFSR = [UInt32](repeating: 0x7FFFF8, count: 9)
    var prevwfout = [Double](repeating: 0.0, count: 9)
    var prevwavdata = [Double](repeating: 0.0, count: 9)
    var prevlowpass = [Double](repeating: 0.0, count: 3)
    var prevbandpass = [Double](repeating: 0.0, count: 3)
    var voiceLowpass = [Double](repeating: 0.0, count: 9)
    var voiceBandpass = [Double](repeating: 0.0, count: 9)

    var cutoff_ratio_8580: Double = 0.0
    let cutoffCoefficients6581: [Double]

    // Voice-Muting (Analyse-Feature): stummgeschaltete Stimmen laufen in der
    // Emulation normal weiter (Envelope, Oszillator, Register-Readbacks bleiben
    // korrekt) — nur ihr Beitrag zum Audio-Mix entfaellt. 9 Eintraege wie die
    // uebrigen Kanal-Arrays (3 Stimmen x bis zu 3 SID-Chips).
    var voiceMuted = [Bool](repeating: false, count: 9)
    // Filter-Bypass (Analyse-Feature): bei false gehen die eigentlich gefilterten
    // Stimmen ungefiltert in den Mix. Die Filter-Zustandsvariablen laufen warm
    // weiter, damit das Wiedereinschalten ohne Knackser/Einschwingen passiert.
    var filterEnabled = true

    let waveTables: CombinedWaveTables

    // ADSR Periods and Tables
    var ADSRperiods = [Double]()
    var ADSRstep = [Double]()
    let ADSR_exptable: [Double] = [
        1, 30, 30, 30, 30, 30, 30, 16, 16, 16, 16, 16, 16, 16, 16, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 8, 4, 4, 4, 4, 4,
        4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
        2,
        2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        1,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        1,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        1,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        1,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        1,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        1,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    ]

    struct CombinedWaveTables: Sendable {
        let triSaw: [Double]
        let pulseSaw: [Double]
        let pulseTriSaw: [Double]
    }

    private static let combinedWaveTables = CombinedWaveTables(
        triSaw: combinedWaveTable(bitmul: 0.8, bitstrength: 2.4, threshold: 0.64),
        pulseSaw: combinedWaveTable(bitmul: 1.4, bitstrength: 1.9, threshold: 0.68),
        pulseTriSaw: combinedWaveTable(bitmul: 0.8, bitstrength: 2.5, threshold: 0.64)
    )

    private static func combinedWaveTable(bitmul: Double, bitstrength: Double, threshold: Double) -> [Double] {
        var table = [Double](repeating: 0, count: 4096)
        for i in 0..<4096 {
            for j in 0..<12 {
                var bitlevel = 0.0
                for k in 0..<12 {
                    let term = bitmul / pow(bitstrength, Double(abs(k - j)))
                    let bit = Double(((i >> k) & 1)) - 0.5
                    bitlevel += term * bit
                }
                table[i] += bitlevel >= threshold ? pow(2.0, Double(j)) : 0.0
            }
            table[i] *= 12.0
        }
        return table
    }

    init(sampleRate: Double, clockMode: SidClockMode = .auto) {
        self.samplerate = sampleRate
        self.clockMode = clockMode
        self.clk_ratio = C64Clock.pal.cpuFrequency / sampleRate
        self.frame_sampleperiod = sampleRate / C64Clock.pal.frameRate

        self.cutoff_ratio_8580 = -2.0 * .pi * (12500.0 / 256.0) / sampleRate
        self.cutoffCoefficients6581 = SIDFilterCurve.coefficients6581(sampleRate: sampleRate)

        self.waveTables = Self.combinedWaveTables

        let period0 = max(self.clk_ratio, 9.0)
        self.ADSRperiods = [
            period0, 32.0, 63.0, 95.0, 149.0, 220.0, 267.0, 313.0,
            392.0, 977.0, 1954.0, 3126.0, 3907.0, 11720.0, 19532.0, 31251.0,
        ]
        self.ADSRstep = [
            ceil(period0 / 9.0), 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
            1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
        ]
    }

    private func initCPU(mempos: UInt16) {
        PC = mempos
        A = 0
        X = 0
        Y = 0
        ST = 0
        SP = 0xFF
    }

    private func initSID() {
        for i in 0xD400...0xD7FF { memory[i] = 0 }
        for i in 0xDE00...0xDFFF { memory[i] = 0 }
        for i in 0..<9 {
            ADSRstate[i] = HOLDZERO_BITMASK
            ratecnt[i] = 0.0
            envcnt[i] = 0.0
            expcnt[i] = 0.0
            prevSR[i] = 0
            phaseaccu[i] = 0.0
            prevaccu[i] = 0.0
            prevwfout[i] = 0.0
            prevwavdata[i] = 0.0
            noise_LFSR[i] = 0x7FFFF8
        }
        sourceMSB = [0.0, 0.0, 0.0]
        sourceMSBrise = [0, 0, 0]
        prevlowpass = [0.0, 0.0, 0.0]
        prevbandpass = [0.0, 0.0, 0.0]
        voiceLowpass = [Double](repeating: 0.0, count: 9)
        voiceBandpass = [Double](repeating: 0.0, count: 9)
    }

    // V1 und PlaySID-spezifische Dateien wiederholen die 32 Bits. Die übrigen
    // PSID-Versionen behalten für weitere Subtunes das letzte Timerbit.
    private func timerModeForCurrentSubtune() -> UInt8 {
        timermode[repeatedSpeedBits ? subtune % 32 : min(subtune, 31)]
    }

    private func initEmulation(subt: Int) {
        if loaded {
            initialized = false
            // Init-Routinen duerfen RAM veraendern. Jeder Neustart braucht das
            // urspruenglich geladene Abbild, auch nach einem anderen Subtune.
            memory = loadedMemory
            subtune = subt
            initCPU(mempos: initaddr)
            initSID()

            // Die Subtune-Nummer wird der init-Routine im Akku uebergeben — einem
            // 8-Bit-Register des C64. Der Parser klemmt die Anzahl bereits auf die
            // vom Format erlaubten 256, aber initSubtune(sub:) ist oeffentlich und
            // koennte auch direkt mit einem groesseren Wert gerufen werden. Ein
            // pruefendes UInt8(...) wuerde dann abstuerzen; abschneiden entspricht
            // dem, was die Hardware und die C-Vorlage tun.
            A = UInt8(truncatingIfNeeded: subtune)
            memory[1] = 0x37
            memory[0x02A6] = clock == .pal ? 1 : 0
            memory[0xDC04] = UInt8(clock.defaultCIATimer & 255)
            memory[0xDC05] = UInt8(clock.defaultCIATimer >> 8)
            usesCIATimer = timerModeForCurrentSubtune() != 0

            for _ in 0..<100000 {
                let result = stepCPU()
                // Auch ein VBI-Tune darf in init einen eigenen CIA-Timer setzen.
                // Lesen der vorbelegten Register allein aendert den Modus nicht.
                if (storadd == 0xDC04 || storadd == 0xDC05) && (memory[1] & 3) != 0 {
                    usesCIATimer = true
                }
                if result >= 0xFE { break }
            }

            if usesCIATimer {
                updateCIAPeriod()
            } else {
                frame_sampleperiod = samplerate / clock.frameRate
            }

            if playaddf == 0 {
                playaddr =
                    ((memory[1] & 3) < 2)
                    ? UInt16(memory[0xFFFE]) | UInt16(memory[0xFFFF]) << 8
                    : UInt16(memory[0x314]) | UInt16(memory[0x315]) << 8
            } else {
                playaddr = playaddf
                if playaddr >= 0xE000 && memory[1] == 0x37 { memory[1] = 0x35 }
            }

            initCPU(mempos: playaddr)
            framecnt = 1.0
            finished = false
            CPUtime = 0.0
            playtime = 0.0
            renderedSamples = 0
            transportTime = 0
            preparedLoop = nil
            initialized = true
        }
    }

    private func synthesizeSample(loop: ViciousProcessor.PreparedLoop?) {
        if loaded && initialized {
            loop?.restoreIfNeeded(in: self, renderedSamples: renderedSamples)
            framecnt -= 1.0
            playtime += 1.0 / samplerate
            transportTime += 1.0 / samplerate
            renderedSamples += 1

            if framecnt <= 0.0 {
                framecnt = frame_sampleperiod
                finished = false
                PC = playaddr
                SP = 0xFF
            }

            if !finished {
                var budgetRemaining = clk_ratio
                while CPUtime <= budgetRemaining {
                    pPC = PC
                    let res = stepCPU()
                    if res >= 0xFE {
                        finished = true
                        break
                    } else {
                        CPUtime += Double(cycles)
                    }

                    let step = applyCPUStepSideEffects()
                    if step.shouldBreak { break }
                    // Nach einem CIA-Timer-Schreibzugriff das Rest-Budget neu setzen,
                    // damit die restlichen Zyklen dieses Samples noch abgearbeitet
                    // werden (nur der play()-Pfad braucht das, runFrameCPU nicht).
                    if step.timerWritten { budgetRemaining = clk_ratio }
                }
                CPUtime -= clk_ratio
            }
        }

        chipOut[0] = renderSID(num: 0, SIDaddr: 0xD400)
        chipOut[1] = SID_address[1] != 0 ? renderSID(num: 1, SIDaddr: Int(SID_address[1])) : 0.0
        chipOut[2] = SID_address[2] != 0 ? renderSID(num: 2, SIDaddr: Int(SID_address[2])) : 0.0
    }

    func play() -> Double {
        synthesizeSample(loop: preparedLoop)
        mix = chipOut[0] + chipOut[1] + chipOut[2]

        let activeVol = SIDamount_vol[min(3, max(1, SIDamount))]
        return mix * volume * activeVol * fadeEnvelope.gain(at: transportTime)
    }

    // Stereo-Variante fuer Multi-SID-Tunes: 1 SID = Mitte; 2 SIDs = Chip 1 links,
    // Chip 2 rechts (jeweils leicht zur Mitte gemischt, kein hartes Panning);
    // 3 SIDs = links / Mitte / rechts. Bei 1 SID identisch zu play() auf beiden
    // Kanaelen.
    func playStereo() -> (left: Double, right: Double) {
        stereoSample(loop: preparedLoop)
    }

    func renderStereo(
        left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>,
        frameCount: Int, loop: ViciousProcessor.PreparedLoop?
    ) {
        for frame in 0..<frameCount {
            let sample = stereoSample(loop: loop)
            left[frame] = Float(sample.left)
            right[frame] = Float(sample.right)
        }
    }

    private func stereoSample(loop: ViciousProcessor.PreparedLoop?) -> (left: Double, right: Double) {
        synthesizeSample(loop: loop)
        let activeVol = SIDamount_vol[min(3, max(1, SIDamount))] * volume * fadeEnvelope.gain(at: transportTime)

        if SIDamount <= 1 {
            let mono = chipOut[0] * activeVol
            return (mono, mono)
        }
        // Panning-Gewichte: 0.75/0.25 statt 1/0 — haerteres Panning zerreisst
        // 2SID-Tunes auf Kopfhoerern.
        let l: Double
        let r: Double
        if SIDamount == 2 {
            // PSID v4 kann Slot 2 auslassen und den zweiten Chip in Slot 3
            // angeben. Für Stereo zählt der aktive Chip, nicht der Slotindex.
            let secondChip = SID_address[1] != 0 ? 1 : 2
            l = chipOut[0] * 0.75 + chipOut[secondChip] * 0.25
            r = chipOut[0] * 0.25 + chipOut[secondChip] * 0.75
        } else {
            l = chipOut[0] * 0.75 + chipOut[1] * 0.5 + chipOut[2] * 0.25
            r = chipOut[0] * 0.25 + chipOut[1] * 0.5 + chipOut[2] * 0.75
        }
        return (l * activeVol, r * activeVol)
    }

    func loadSID(sidFile: SidFileData) -> ViciousProcessor.LoadResult {
        loaded = false
        initialized = false
        preparedLoop = nil
        loopFileData = sidFile.binaryData
        initSID()

        loadaddr = sidFile.loadAddr
        initaddr = sidFile.initAddr
        playaddf = sidFile.playAddr
        playaddr = sidFile.playAddr
        subtune_amount = sidFile.subtuneAmount
        repeatedSpeedBits = sidFile.usesRepeatedSpeedBits

        for i in 0..<32 {
            // RSID reserviert die Speed-Bits als null, startet aber mit CIA-IRQ.
            timermode[i] = (sidFile.isRSID || sidFile.timermodes[i]) ? 1 : 0
        }

        // Copy C64 binary code into memory buffer
        for i in 0..<memory.count { memory[i] = 0 }
        let binary = sidFile.binaryData
        let count = binary.count
        // Fehlerhafte SID: ragt der Payload ueber das 64-KB-C64-RAM (memory.count,
        // = 0x10000) hinaus, koennen die ueberstehenden Bytes nicht geladen werden.
        // Die Kopierschleife klemmt sie ohnehin sicher ab (targetIdx-Check), aber wir
        // warnen zusaetzlich — sonst liefe ein solcher Tune unbemerkt nur teilweise
        // geladen, und die CPU spraenge spaeter in genullten (statt echten) Speicher.
        for i in 0..<count {
            let targetIdx = Int(loadaddr) + i
            if targetIdx < memory.count {
                memory[targetIdx] = binary[i]
            }
        }
        loadedMemory = memory

        filePreferredModel = Double(sidFile.prefModel)
        filePreferredModel2 = Double(sidFile.prefModel2)
        filePreferredModel3 = Double(sidFile.prefModel3)
        applyCurrentModel()
        clock = clockMode.resolve(sidFile.clockPreference)
        clk_ratio = clock.cpuFrequency / samplerate
        ADSRperiods[0] = max(clk_ratio, 9)
        ADSRstep[0] = ceil(ADSRperiods[0] / 9)

        SID_address[1] = sidFile.secondSidAddress
        SID_address[2] = sidFile.thirdSidAddress

        SIDamount = 1 + (SID_address[1] > 0 ? 1 : 0) + (SID_address[2] > 0 ? 1 : 0)
        loaded = true

        return ViciousProcessor.LoadResult(
            metadata: sidFile.metadata,
            diagnostics: ViciousProcessor.loadDiagnostics(for: sidFile)
        )
    }

    /// Auf einen Subtune umschalten.
    ///
    /// Klemmt beide Grenzen, bevor die Subtune-Nummer als Tabellenindex dient.
    func initSubtune(sub: Int) {
        let upperBound = max(0, subtune_amount - 1)
        initEmulation(subt: min(max(0, sub), upperBound))
    }

    func setVolume(vol: Double) {
        self.volume = vol
    }

    func setFadeEnvelope(_ envelope: PlaybackFadeEnvelope, hasLoop: Bool? = nil) {
        let offset = transportTime - playtime
        let isLooping = hasLoop ?? (preparedLoop != nil)
        fadeEnvelope = PlaybackFadeEnvelope(
            songEnd: isLooping ? nil : envelope.songEnd.map { $0 + offset },
            timerEnd: envelope.timerEnd.map { $0 + offset }, seconds: envelope.seconds)
    }

    // Aktuelles SID-Modell anwenden: Nutzer-Override hat Vorrang (gilt dann fuer
    // alle Chips), sonst die Datei-Praeferenz — pro Chip, wobei 0 (= keine eigene
    // Angabe fuer Chip 2/3) auf das Modell des ersten Chips zurueckfaellt.
    private func applyCurrentModel() {
        if let override = modelOverride {
            preferred_SID_model[0] = override
            preferred_SID_model[1] = override
            preferred_SID_model[2] = override
            return
        }
        preferred_SID_model[0] = filePreferredModel
        preferred_SID_model[1] = filePreferredModel2 > 0 ? filePreferredModel2 : filePreferredModel
        preferred_SID_model[2] = filePreferredModel3 > 0 ? filePreferredModel3 : filePreferredModel
    }

    // Nutzer-Override fuer das SID-Modell (nil = Auto = der Datei folgen). Wirkt
    // live — der naechste synthetisierte Sample nutzt das gewaehlte Modell.
    func setModelOverride(_ model: Double?) {
        preparedLoop = nil
        modelOverride = model
        applyCurrentModel()
    }

    // Stimme 0..2 stummschalten (wirkt live). Gilt fuer die entsprechende Stimme
    // auf ALLEN SID-Chips (Multi-SID-Tunes: Stimme v = Kanaele v, v+3, v+6).
    func setVoiceMuted(voice: Int, muted: Bool) {
        guard voice >= 0 && voice < SID_CHANNEL_AMOUNT else { return }
        preparedLoop = nil
        voiceMuted[voice] = muted
        voiceMuted[voice + 3] = muted
        voiceMuted[voice + 6] = muted
    }

    func setChannelMuted(channel: Int, muted: Bool) {
        guard (0..<9).contains(channel) else { return }
        preparedLoop = nil
        voiceMuted[channel] = muted
    }

    @discardableResult
    func setMutedChannels(_ muted: [Bool]) -> Bool {
        guard muted.count == 9 else { return false }
        preparedLoop = nil
        for channel in voiceMuted.indices { voiceMuted[channel] = muted[channel] }
        return true
    }

    func setMutedChannels(mask: UInt16) {
        for channel in voiceMuted.indices {
            voiceMuted[channel] = mask & (1 << channel) != 0
        }
    }

    // SID-Filter ueberbruecken/aktivieren (wirkt live, s. Kommentar am Feld).
    func setFilterEnabled(_ enabled: Bool) {
        preparedLoop = nil
        filterEnabled = enabled
    }

    // Seiteneffekte eines CPU-Schritts bei Wiedergabe und samplegetreuem Seek:
    // Kernal-Abbruch-Erkennung, CIA-Timer-Nachfuehrung (frame_sampleperiod),
    // SID-Register-Spiegelung und der Whittaker-Workaround.
    // Rueckgabe: shouldBreak = Aufrufer soll die CPU-Schleife verlassen;
    // timerWritten = frame_sampleperiod wurde neu gesetzt (nur play() nutzt das,
    // um sein Rest-Budget nachzuziehen).
    @inline(__always)
    private func applyCPUStepSideEffects() -> (shouldBreak: Bool, timerWritten: Bool) {
        if (memory[1] & 3) > 1 && pPC < 0xE000 && (PC == 0xEA31 || PC == 0xEA81) {
            finished = true
            return (true, false)
        }
        var timerWritten = false
        if (storadd == 0xDC05 || storadd == 0xDC04) && (memory[1] & 3) != 0 && usesCIATimer {
            updateCIAPeriod()
            timerWritten = true
        }
        if storadd >= 0xD420 && storadd < 0xD800 && (memory[1] & 3) != 0 {
            let isSec = SID_address[1] <= storadd && storadd < (SID_address[1] &+ 0x1F)
            let isThird = SID_address[2] <= storadd && storadd < (SID_address[2] &+ 0x1F)
            if !isSec && !isThird {
                memory[Int(storadd & 0xD41F)] = memory[Int(storadd)]
            }
        }
        // Whittaker workaround
        if addr == 0xD404 && (memory[0xD404] & 1) == 0 { ADSRstate[0] &= 0x3E }
        if addr == 0xD40B && (memory[0xD40B] & 1) == 0 { ADSRstate[1] &= 0x3E }
        if addr == 0xD412 && (memory[0xD412] & 1) == 0 { ADSRstate[2] &= 0x3E }
        return (false, timerWritten)
    }

    var sampleRate: Double { samplerate }

    private func updateCIAPeriod() {
        // Der CIA zaehlt einschliesslich Null: ein Latch von N dauert N+1 Takte.
        let latch = UInt16(memory[0xDC04]) | UInt16(memory[0xDC05]) << 8
        frame_sampleperiod = (Double(latch) + 1) / clk_ratio
    }

    func seek(seconds: Double) {
        try? seekCancellable(seconds: seconds, cancellationCheck: {})
    }

    func seekCancellable(seconds: Double, cancellationCheck: () throws -> Void) throws {
        guard loaded else { return }
        let target = ViciousProcessor.normalizedSeekSeconds(seconds)
        initEmulation(subt: subtune)
        // SID-Readbacks beeinflussen auch den CPU-Kontrollfluss. Nur CPU-Frames
        // vorzuspulen laesst ENV3/OSC3 stehen und rekonstruiert einen anderen Song.
        let samples = Int((target * samplerate).rounded(.down))
        for index in 0..<samples {
            if index.isMultiple(of: 4096) { try cancellationCheck() }
            synthesizeSample(loop: preparedLoop)
        }
    }

    func getChannelsData() -> SidVisuals {
        func chip(_ index: Int) -> SidChipVisuals {
            guard SID_address[index] != 0 else { return .silent }
            let base = Int(SID_address[index]), channel = index * 3
            func frequency(_ voice: Int) -> Int {
                let address = base + voice * 7
                return Int(UInt16(memory[address]) | UInt16(memory[address + 1]) << 8)
            }
            func pulsewidth(_ voice: Int) -> Float {
                let address = base + voice * 7
                return Float(Double(UInt16(memory[address + 2]) | UInt16(memory[address + 3] & 0x0F) << 8) / 4096.0)
            }
            var result = SidChipVisuals(
                envelopes: (
                    Float(envcnt[channel] / 255), Float(envcnt[channel + 1] / 255), Float(envcnt[channel + 2] / 255)
                ),
                frequencies: (frequency(0), frequency(1), frequency(2)),
                gates: (Int(memory[base + 4] & 1), Int(memory[base + 11] & 1), Int(memory[base + 18] & 1)),
                waveforms: (Int(memory[base + 4] & 0xF0), Int(memory[base + 11] & 0xF0), Int(memory[base + 18] & 0xF0)),
                pulsewidths: (pulsewidth(0), pulsewidth(1), pulsewidth(2)))
            result.baseAddress = SID_address[index]
            // Reiner Speicher-Peek: POTX/POTY werden nicht als gelesen ausgegeben.
            for offset in 0...0x18 { result.registers[offset] = memory[base + offset] }
            result.registers[0x1b] = memory[base + 0x1b]
            result.registers[0x1c] = memory[base + 0x1c]
            return result
        }
        return SidVisuals(chips: (chip(0), chip(1), chip(2)), playtime: playtime)
    }

}

struct SafeMemory: Sendable {
    var data = [UInt8](repeating: 0, count: 65536)

    subscript(index: Int) -> UInt8 {
        get {
            data[index & 0xFFFF]
        }
        set {
            data[index & 0xFFFF] = newValue
        }
    }

    subscript(index: UInt16) -> UInt8 {
        get {
            data[Int(index)]
        }
        set {
            data[Int(index)] = newValue
        }
    }

    subscript(index: UInt32) -> UInt8 {
        get {
            data[Int(index & 0xFFFF)]
        }
        set {
            data[Int(index & 0xFFFF)] = newValue
        }
    }

    var count: Int { 65536 }

    func snapshot() -> [UInt8] {
        data.withUnsafeBufferPointer { Array($0) }
    }

    mutating func detach() {
        data = snapshot()
    }

    mutating func restore(_ bytes: [UInt8]) {
        copyLoopElements(&data, bytes)
    }
}

// Snapshot und Ziel besitzen getrennte Speicher. Kein Array-Austausch, der
// beim nächsten Sample Copy-on-write und eine Allokation auslösen würde.
func copyLoopElements<T>(_ target: inout [T], _ source: [T]) {
    precondition(target.count == source.count)
    target.withUnsafeMutableBufferPointer { destination in
        source.withUnsafeBufferPointer { origin in
            if let to = destination.baseAddress, let from = origin.baseAddress {
                to.update(from: from, count: origin.count)
            }
        }
    }
}
