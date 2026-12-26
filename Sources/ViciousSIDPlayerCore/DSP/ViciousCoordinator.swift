import Foundation

// AVFoundation und Combine sind Apple-Frameworks und existieren unter Linux nicht.
// Alles, was direkt darauf aufbaut (der ViciousCoordinator mit AVAudioEngine und
// ObservableObject), wird deshalb weiter unten plattform-geguardet. Der Guard prueft
// AVFoundation stellvertretend fuer beide Frameworks: Wo es AVFoundation gibt (macOS,
// iOS), gibt es auch Combine.
#if canImport(AVFoundation)
    import AVFoundation
    import Combine
    import OSLog
#endif

// Desktop verwendet den synchronisierten Puffer für PCM-Sink und Steuerthread.
public final class RealtimeVisualsBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var visuals: SidVisuals = .silent
    public init() {}

    public func write(_ value: SidVisuals) {
        lock.withLock { visuals = value }
    }

    public func write(
        envelopes: (Float, Float, Float), frequencies: (Int, Int, Int),
        gates: (Int, Int, Int), waveforms: (Int, Int, Int),
        pulsewidths: (Float, Float, Float), playtime: Double
    ) {
        let first = SidChipVisuals(
            envelopes: envelopes, frequencies: frequencies, gates: gates,
            waveforms: waveforms, pulsewidths: pulsewidths)
        write(SidVisuals(chips: (first, .silent, .silent), playtime: playtime))
    }

    public func updatePlaytime(_ playtime: Double) {
        lock.withLock { visuals.playtime = playtime }
    }

    public func readVisuals() -> SidVisuals {
        lock.withLock { visuals }
    }

    public func read() -> (
        envelopes: (Float, Float, Float), frequencies: (Int, Int, Int),
        gates: (Int, Int, Int), waveforms: (Int, Int, Int),
        pulsewidths: (Float, Float, Float), playtime: Double
    ) {
        let value = readVisuals()
        return (value.envelopes, value.frequencies, value.gates, value.waveforms, value.pulsewidths, value.playtime)
    }
}

/// Der Anzeigestand der drei SID-Stimmen fuer die Oszilloskope.
///
/// Ein Wert und kein Strom von Benachrichtigungen: Wer ihn braucht, holt ihn
/// sich beim Zeichnen ab (`ViciousCoordinator.currentVisuals()`).
public struct VoiceVisuals: Sendable, Equatable {
    /// Huellkurve je Stimme, 0…1.
    public let envelopes: [Float]
    /// Roher SID-Frequenzwert je Stimme.
    public let frequencies: [Int]
    /// Gate-Bit je Stimme (0 oder 1).
    public let gates: [Int]
    /// Wellenform-Bits je Stimme.
    public let waveforms: [Int]
    /// Pulsbreite je Stimme, 0…1.
    public let pulsewidths: [Float]

    public init(
        envelopes: [Float], frequencies: [Int], gates: [Int],
        waveforms: [Int], pulsewidths: [Float]
    ) {
        self.envelopes = envelopes
        self.frequencies = frequencies
        self.gates = gates
        self.waveforms = waveforms
        self.pulsewidths = pulsewidths
    }

    /// Alles still — der Stand im Stop-Zustand.
    public static let silent = VoiceVisuals(
        envelopes: [0, 0, 0],
        frequencies: [0, 0, 0],
        gates: [0, 0, 0],
        waveforms: [0, 0, 0],
        pulsewidths: [0.5, 0.5, 0.5])
}

// Der Coordinator selbst ist Apple-only: Er haengt an AVAudioEngine (Audioausgabe) und
// an Combine/ObservableObject (@Published fuer die SwiftUI-Bindung). Beides gibt es unter
// Linux nicht, deshalb faellt die ganze Klasse dort aus der Uebersetzung heraus.
#if canImport(AVFoundation)
    @MainActor
    public final class ViciousCoordinator: ObservableObject {
        public enum PlaybackError: LocalizedError, Equatable, Sendable {
            case invalidFormat
            case sessionActivation
            case engineStart
            case seekPreparation

            public var errorDescription: String? {
                switch self {
                case .invalidFormat: return CoreLocalization.string("Stereo-Audioformat konnte nicht erstellt werden.")
                case .sessionActivation: return CoreLocalization.string("Audiositzung konnte nicht aktiviert werden.")
                case .engineStart: return CoreLocalization.string("Audioausgabe konnte nicht gestartet werden.")
                case .seekPreparation:
                    return CoreLocalization.string("Neue Wiedergabeposition konnte nicht vorbereitet werden.")
                }
            }
        }

        @Published public private(set) var playbackError: PlaybackError?
        private let logger = Logger(subsystem: "ViciousSIDPlayer", category: "audio")
        @Published public var isPlaying = false
        // Pausiert (im Gegensatz zu gestoppt): Wiedergabe haelt an, Emulations-Stand
        // bleibt erhalten. Das Oszilloskop friert dann das letzte Bild ein, statt auf
        // die Null-Linie zu springen.
        @Published public var isPaused = false
        @Published public var trackName = CoreLocalization.string("Kein Song geladen")
        @Published public var composer = CoreLocalization.string("Unbekannter Komponist")
        @Published public var info = "Vicious SID Player"
        @Published public var currentSubtune = 0
        @Published public var subtunesCount = 1
        @Published public var elapsedSeconds: Double = 0.0
        @Published public var prefModel: Int = 8580
        // Nutzer-Override des SID-Modells: nil = Auto (Datei-Praeferenz), 6581 oder 8580.
        @Published public var modelOverride: Int? = nil
        @Published public private(set) var clockMode: SidClockMode = .auto
        @Published public private(set) var clockPreference: SidClockPreference = .unknown
        public var effectiveClock: C64Clock { clockMode.resolve(clockPreference) }
        // Nur Nutzerentscheidungen werden veröffentlicht; Registerwerte bleiben
        // im festen Echtzeitpuffer und werden beim Zeichnen gelesen.
        @Published public private(set) var analysisMix = AnalysisMix()
        @Published public private(set) var activeSIDChips = [0]
        @Published public private(set) var sidBaseAddresses: [UInt32] = [0xd400, 0, 0]
        @Published public private(set) var preferredChipModels = [8580, 8580, 8580]
        public var voiceMuted: [Bool] {
            get { Array(analysisMix.channelMuted.prefix(3)) }
            set {
                guard newValue.count == 3 else { return }
                var mix = analysisMix
                for voice in 0..<3 { mix.setVoiceMuted(voice, muted: newValue[voice]) }
                analysisMix = mix
                applyAnalysisMix()
            }
        }
        public var effectiveChannelMuted: [Bool] { analysisMix.effectiveMuted(activeChips: activeSIDChips) }
        @Published public var filterEnabled = true
        @Published public private(set) var playbackLoop = PlaybackLoop()
        @Published public private(set) var isPreparingLoop = false
        @Published public private(set) var loopError: String?
        private var loopTask: Task<Void, Never>?
        private var loopGeneration = 0
        private var loopDuration = 360.0
        private var loopSnapshot: ViciousProcessor.PreparedLoop?

        // Ein Neustart des iOS-Audiodienstes erfordert einen neuen Engine-Graphen.
        private var audioEngine = AVAudioEngine()
        private let startEngine: (AVAudioEngine) throws -> Void
        private var sourceNode: AVAudioSourceNode?

        private var activeSid: SidFileData?
        public var hasSID: Bool { activeSid != nil }
        private var renderer: RealtimeSIDRender?
        private var renderControls: RealtimeSIDRender.Controls?
        private var visualFallback = SidVisuals.silent
        private(set) var seekTask: Task<Void, Never>?
        private var seekGeneration = 0
        public var isPreparingSeek: Bool { seekTask != nil }
        private var uiUpdateTimer: Timer?
        // Nur die Laufzeit wird gespiegelt; schnelle Stimmenwerte liest die
        // Zeichenansicht direkt. Siehe setUIUpdateInterval().
        private var uiUpdateInterval: TimeInterval = 0.1
        private var currentVolume: Float = 0.3
        private var fadeEnvelope = PlaybackFadeEnvelope()
        // Zielposition eines Seeks, der im gestoppten Zustand angefordert wurde (dann
        // gibt es noch keinen Processor). play() wendet sie beim Aufbau an, damit die
        // Wiedergabe an der per Slider gewaehlten Stelle beginnt.
        private var pendingSeekSeconds: Double?

        public convenience init() {
            self.init(startEngine: { try $0.start() })
        }

        init(startEngine: @escaping (AVAudioEngine) throws -> Void) {
            self.startEngine = startEngine
        }

        // Der Parser kennt keinen Dateinamen; beide Apps liefern ihn als Rückfall.
        public func setSid(_ fileData: SidFileData, fallbackTitle: String? = nil) {
            stop()
            playbackLoop.clear()
            self.activeSid = fileData
            let fallback = fallbackTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
            if !fileData.metadata.hasTitle, let fallback, !fallback.isEmpty {
                self.trackName = fallback
            } else {
                self.trackName = fileData.metadata.title
            }
            self.composer = fileData.metadata.author
            self.info = fileData.metadata.info
            self.subtunesCount = fileData.metadata.subtunesCount
            self.currentSubtune = 0
            self.elapsedSeconds = 0.0
            self.prefModel = fileData.prefModel
            self.clockPreference = fileData.clockPreference
            sidBaseAddresses = [0xd400, fileData.secondSidAddress, fileData.thirdSidAddress]
            activeSIDChips =
                [0] + (fileData.secondSidAddress != 0 ? [1] : []) + (fileData.thirdSidAddress != 0 ? [2] : [])
            preferredChipModels = [
                fileData.prefModel,
                fileData.prefModel2 == 0 ? fileData.prefModel : fileData.prefModel2,
                fileData.prefModel3 == 0 ? fileData.prefModel : fileData.prefModel3,
            ]
        }

        public func play() {
            guard let sid = activeSid, !isPlaying else { return }
            playbackError = nil
            if seekTask != nil {
                markPlaying()
                return
            }

            if sourceNode != nil {
                // Engine, Source-Node und DSP bleiben während der Pause bestehen.
                if startAudioEngine() {
                    markPlaying()
                    if playbackLoop.isEnabled, loopSnapshot == nil, loopTask == nil { prepareActiveLoop() }
                }
                return
            }

            let mixer = audioEngine.mainMixerNode
            mixer.outputVolume = currentVolume * currentVolume
            let deviceRate = mixer.outputFormat(forBus: 0).sampleRate
            let sampleRate = deviceRate.isFinite && deviceRate > 0 ? deviceRate : 44_100
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
                let message = String(
                    format: CoreLocalization.string("Stereoformat für Samplerate %@ Hz fehlt."),
                    String(sampleRate))
                logger.error("\(message, privacy: .public)")
                playbackError = .invalidFormat
                return
            }

            #if os(iOS)
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playback, mode: .default)
                    try session.setActive(true)
                } catch {
                    report(.sessionActivation, underlying: error)
                    return
                }
            #endif

            let mix = renderMix
            let processor = Self.makeRealtimeProcessor(
                sid: sid, subtune: currentSubtune, sampleRate: sampleRate,
                clockMode: clockMode, mix: mix)
            let controls = RealtimeSIDRender.Controls(processor: processor, mix: mix, fade: effectiveFadeEnvelope)
            let renderer = RealtimeSIDRender(sampleRate: sampleRate, controls: controls)
            let renderBlock:
                @Sendable (
                    UnsafeMutablePointer<ObjCBool>, UnsafePointer<AudioTimeStamp>, UInt32,
                    UnsafeMutablePointer<AudioBufferList>
                ) -> OSStatus = { _, _, frameCount, outputData in
                    let buffers = UnsafeMutableAudioBufferListPointer(outputData)
                    guard buffers.count >= 2,
                        let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                        let right = buffers[1].mData?.assumingMemoryBound(to: Float.self)
                    else {
                        return kAudio_ParamError
                    }
                    renderer.render(left: left, right: right, frameCount: Int(frameCount))
                    return noErr
                }

            let sourceNode = AVAudioSourceNode(format: format, renderBlock: renderBlock)
            self.sourceNode = sourceNode
            self.renderer = renderer
            renderControls = controls
            visualFallback = processor.initialVisuals
            audioEngine.attach(sourceNode)
            audioEngine.connect(sourceNode, to: mixer, format: format)

            if let requestedSeek = pendingSeekSeconds {
                pendingSeekSeconds = nil
                markPlaying()
                seek(seconds: requestedSeek)
            } else if startAudioEngine(keepSourceOnFailure: false) {
                markPlaying()
                prepareActiveLoop()
            }
        }

        private func markPlaying() {
            isPlaying = true
            isPaused = false
            startUIUpdates()
        }

        @discardableResult
        private func startAudioEngine(keepSourceOnFailure: Bool = true) -> Bool {
            do {
                if !audioEngine.isRunning { try startEngine(audioEngine) }
                return true
            } catch {
                if !keepSourceOnFailure { removeSource() }
                isPlaying = false
                isPaused = sourceNode != nil
                stopUIUpdates()
                report(.engineStart, underlying: error)
                return false
            }
        }

        private func report(_ failure: PlaybackError, underlying: Error) {
            let heading = CoreLocalization.string("Wiedergabefehler")
            logger.error(
                "\(heading, privacy: .public) \(String(describing: failure), privacy: .public): \(String(describing: underlying), privacy: .private)"
            )
            playbackError = failure
        }

        private func removeSource() {
            // Der Callback besitzt den Renderpfad bis der Graph angehalten ist.
            audioEngine.stop()
            if let sourceNode {
                audioEngine.disconnectNodeOutput(sourceNode)
                audioEngine.detach(sourceNode)
            }
            sourceNode = nil
            renderer = nil
            renderControls = nil
            isPaused = false
        }

        // Pause: haelt die Wiedergabe an, BEHAELT aber Processor, Source-Node und
        // Emulations-Stand — play() setzt danach genau hier fort. Im Gegensatz zu
        // stop(), das alles abbaut und an den Anfang zuruecksetzt.
        public func pause() {
            guard isPlaying else { return }
            audioEngine.pause()
            isPlaying = false
            isPaused = true
            stopUIUpdates()
        }

        public func stop() {
            playbackLoop.setEnabled(false)
            cancelLoopPreparation()
            cancelSeekPreparation()
            removeSource()
            isPlaying = false
            stopUIUpdates()
            playbackError = nil
            pendingSeekSeconds = nil
            elapsedSeconds = 0
            visualFallback = .silent
        }

        /// Wirft die Audio-Engine weg und legt eine neue an.
        ///
        /// Gebraucht wird das nach `mediaServicesWereReset`: Der Audiodienst des
        /// Systems ist neu gestartet, die alte Engine ist tot. `stop()` allein
        /// genuegt nicht — es baut zwar den Source-Node ab und wirft den Emulator
        /// weg, benutzt danach aber weiter dieselbe (ungueltige) Engine.
        ///
        /// Der Aufrufer baut anschliessend seinen Titel neu auf; der Zustand hier
        /// ist danach derselbe wie nach `stop()`, also Anfang.
        public func rebuildAudioEngine() {
            stop()
            audioEngine = AVAudioEngine()
            audioEngineGeneration &+= 1
        }

        /// Wie oft die Engine schon neu angelegt wurde. Nur zur Diagnose (und um
        /// den Neuaufbau ueberhaupt pruefbar zu machen) — die Wiedergabe rechnet
        /// nicht damit.
        public private(set) var audioEngineGeneration = 0

        public func setVolume(_ vol: Float) {
            self.currentVolume = vol
            // Psychoakustische Lautstaerke-Kurve (quadratisch) — einzige Stelle, an der
            // die Master-Lautstaerke angewandt wird. Der Processor bleibt bei 1.0, damit
            // der Regler nicht doppelt (effektiv kubisch) wirkt.
            audioEngine.mainMixerNode.outputVolume = vol * vol
        }

        public func setFadeEnvelope(_ envelope: PlaybackFadeEnvelope) {
            fadeEnvelope = envelope
            publishControls()
        }

        // SID-Modell-Override setzen (nil = Auto). Wirkt live auf den laufenden Song.
        public func setModelOverride(_ model: Int?) {
            self.modelOverride = model
            prepareActiveLoop()
        }

        public func setClockMode(_ mode: SidClockMode) {
            guard mode != clockMode else { return }
            clockMode = mode
            // Ein anderer Takt veraendert CPU, Huellkurven und Oszillatoren. Der
            // Zielstand wird deshalb wie beim Seek im Hintergrund neu aufgebaut.
            if renderer != nil { seek(seconds: elapsedSeconds, preserveLoop: true) }
            prepareActiveLoop()
        }

        // Stimme 1-3 stumm/laut schalten (Analyse; wirkt live auf den laufenden Song).
        public func toggleVoiceMuted(_ voice: Int) {
            guard voice >= 0 && voice < voiceMuted.count else { return }
            var mix = analysisMix
            mix.setVoiceMuted(voice, muted: !mix.channelMuted[voice])
            analysisMix = mix
            applyAnalysisMix()
        }

        public func toggleChannelMuted(_ channel: Int) {
            analysisMix.toggleChannelMuted(channel)
            applyAnalysisMix()
        }
        public func toggleChipMuted(_ chip: Int) {
            analysisMix.toggleChipMuted(chip)
            applyAnalysisMix()
        }
        public func toggleChannelSolo(_ channel: Int) {
            analysisMix.toggleSolo(channel)
            applyAnalysisMix()
        }
        public func clearSolos() {
            analysisMix.clearSolos()
            applyAnalysisMix()
        }
        private func applyAnalysisMix() {
            prepareActiveLoop()
        }
        public func modelForChip(_ chip: Int) -> Int {
            modelOverride ?? (preferredChipModels.indices.contains(chip) ? preferredChipModels[chip] : prefModel)
        }

        // SID-Filter an/aus (Analyse; wirkt live auf den laufenden Song).
        public func toggleFilterEnabled() {
            filterEnabled.toggle()
            prepareActiveLoop()
        }

        private var effectiveFadeEnvelope: PlaybackFadeEnvelope {
            PlaybackFadeEnvelope(
                songEnd: playbackLoop.isEnabled ? nil : fadeEnvelope.songEnd,
                timerEnd: fadeEnvelope.timerEnd, seconds: fadeEnvelope.seconds)
        }

        public func setLoopDuration(_ seconds: Double) {
            guard seconds != loopDuration else { return }
            loopDuration = seconds
            let before = playbackLoop
            playbackLoop.constrain(to: seconds)
            if playbackLoop != before { prepareActiveLoop() }
        }
        public func setLoopStart() {
            playbackLoop.setStart(elapsedSeconds, duration: min(loopDuration, ViciousProcessor.maximumSeekSeconds))
            prepareActiveLoop()
        }
        public func setLoopEnd() {
            playbackLoop.setEnd(elapsedSeconds, duration: loopDuration)
            prepareActiveLoop()
        }
        public func setLoopEnabled(_ enabled: Bool) {
            playbackLoop.setEnabled(enabled)
            prepareActiveLoop()
        }
        public func clearLoop() {
            playbackLoop.clear()
            prepareActiveLoop()
        }
        /// Nach einem Engine-Neuaufbau darf das Frontend die Sitzungsauswahl nur
        /// bei derselben nachweislich unveränderten Datei und demselben Subtune übernehmen.
        public func restoreLoop(_ selection: PlaybackLoop) {
            playbackLoop = selection
            playbackLoop.constrain(to: loopDuration)
            prepareActiveLoop()
        }
        private var renderMix: RealtimeSIDRender.Mix {
            RealtimeSIDRender.Mix(model: modelOverride, muted: effectiveChannelMuted, filterEnabled: filterEnabled)
        }

        private func publishControls() {
            guard let renderer, var controls = renderControls else { return }
            controls.mix = renderMix
            // Während eines Takt-Seeks kann der Loop vor dem neuen Processor fertig
            // werden. Der Snapshot bleibt bis zum Tausch auf dem MainActor.
            controls.loop = controls.processor.clockMode == clockMode ? loopSnapshot : nil
            controls.fade = effectiveFadeEnvelope
            controls.fadeVersion &+= 1
            renderControls = controls
            renderer.publish(controls)
        }

        private func replaceProcessor(_ processor: RealtimeSIDProcessor) {
            guard var controls = renderControls else { return }
            controls.processor = processor
            controls.processorVersion &+= 1
            renderControls = controls
            visualFallback = processor.initialVisuals
            publishControls()
        }

        private func cancelLoopPreparation() {
            loopGeneration &+= 1
            loopTask?.cancel()
            loopTask = nil
            loopSnapshot = nil
            isPreparingLoop = false
            publishControls()
        }

        private func prepareActiveLoop() {
            cancelLoopPreparation()
            loopError = nil
            guard playbackLoop.isEnabled, let range = playbackLoop.range,
                let sid = activeSid, let rate = renderer?.sampleRate
            else { return }
            let generation = loopGeneration
            let sub = currentSubtune
            let model = modelOverride
            let muted = effectiveChannelMuted
            let filter = filterEnabled
            let clock = clockMode
            isPreparingLoop = true
            loopTask = Task { [weak self] in
                do {
                    let snapshot = try await Self.prepareInBackground {
                        try ViciousProcessor.prepareLoop(
                            sid: sid, subtune: sub, sampleRate: rate,
                            range: range, model: model, muted: muted, filterEnabled: filter, clockMode: clock
                        ) {
                            try Task.checkCancellation()
                        }
                    }
                    guard let self, self.loopGeneration == generation else { return }
                    self.loopTask = nil
                    self.isPreparingLoop = false
                    self.loopSnapshot = snapshot
                    self.publishControls()
                } catch is CancellationError {
                    return
                } catch {
                    guard let self, self.loopGeneration == generation else { return }
                    self.playbackLoop.setEnabled(false)
                    self.cancelLoopPreparation()
                    let message = CoreLocalization.string("A/B-Schleife konnte nicht vorbereitet werden.")
                    self.logger.error("\(message, privacy: .public) \(String(describing: error), privacy: .private)")
                    self.loopError = message
                }
            }
        }

        public func currentRegisters(chip: Int) -> SidChipVisuals {
            currentVisualSnapshot().chip(chip)
        }

        private func currentVisualSnapshot() -> SidVisuals {
            guard seekTask == nil, let renderControls, let snapshot = renderer?.currentVisuals(),
                snapshot.processorVersion == renderControls.processorVersion
            else { return visualFallback }
            return snapshot.value
        }

        private func cancelSeekPreparation() {
            seekGeneration &+= 1
            seekTask?.cancel()
            seekTask = nil
        }

        public func seek(seconds: Double) {
            seek(seconds: seconds, preserveLoop: false)
        }

        private func seek(seconds: Double, preserveLoop: Bool) {
            let target = ViciousProcessor.normalizedSeekSeconds(seconds)
            if !preserveLoop { playbackLoop.seek(to: target) }
            if !playbackLoop.isEnabled { cancelLoopPreparation() }
            let previousVisuals = currentVisualSnapshot()
            cancelSeekPreparation()
            playbackError = nil

            if let rate = renderer?.sampleRate, let sid = activeSid {
                audioEngine.pause()
                let generation = seekGeneration
                let sub = currentSubtune
                let clock = clockMode
                let mix = renderMix
                seekTask = Task { [weak self] in
                    do {
                        let prepared = try await Self.prepareInBackground {
                            let engine = try Self.prepareSeekEngine(
                                sid: sid, subtune: sub, sampleRate: rate,
                                clockMode: clock, mix: mix, seconds: target)
                            return RealtimeSIDProcessor(engine: engine, clockMode: clock)
                        }
                        guard let self, self.seekGeneration == generation else { return }
                        self.seekTask = nil
                        self.replaceProcessor(prepared)
                        if self.isPlaying { self.startAudioEngine() }
                        if self.playbackLoop.isEnabled, self.loopSnapshot == nil, self.loopTask == nil {
                            self.prepareActiveLoop()
                        }
                    } catch is CancellationError {
                        return
                    } catch {
                        guard let self, self.seekGeneration == generation else { return }
                        self.seekTask = nil
                        self.elapsedSeconds = self.currentVisualSnapshot().playtime
                        self.stopUIUpdates()
                        self.isPlaying = false
                        self.isPaused = true
                        self.report(.seekPreparation, underlying: error)
                    }
                }
            } else {
                pendingSeekSeconds = target
            }
            visualFallback = previousVisuals
            visualFallback.playtime = target
            elapsedSeconds = target
        }

        private nonisolated static func prepareInBackground<Value: Sendable>(
            _ work: @escaping @Sendable () throws -> Value
        ) async throws -> Value {
            try await withThrowingTaskGroup(of: Value.self) { group in
                guard group.addTaskUnlessCancelled(operation: { try work() }) else { throw CancellationError() }
                guard let result = try await group.next() else { throw CancellationError() }
                try Task.checkCancellation()
                return result
            }
        }

        private nonisolated static func makeEngine(
            sid: SidFileData, subtune: Int, sampleRate: Double,
            clockMode: SidClockMode, mix: RealtimeSIDRender.Mix
        ) -> SidEngineState {
            let engine = SidEngineState(sampleRate: sampleRate, clockMode: clockMode)
            _ = engine.loadSID(sidFile: sid)
            engine.setModelOverride(mix.model)
            engine.setMutedChannels(mask: mix.muteMask)
            engine.setFilterEnabled(mix.filterEnabled)
            engine.initSubtune(sub: subtune)
            return engine
        }

        private nonisolated static func makeRealtimeProcessor(
            sid: SidFileData, subtune: Int, sampleRate: Double, clockMode: SidClockMode,
            mix: RealtimeSIDRender.Mix
        ) -> RealtimeSIDProcessor {
            let engine = makeEngine(sid: sid, subtune: subtune, sampleRate: sampleRate, clockMode: clockMode, mix: mix)
            return RealtimeSIDProcessor(engine: engine, clockMode: clockMode)
        }

        nonisolated static func prepareSeekEngine(
            sid: SidFileData, subtune: Int, sampleRate: Double,
            clockMode: SidClockMode, mix: RealtimeSIDRender.Mix,
            seconds: Double
        ) throws -> SidEngineState {
            try Task.checkCancellation()
            let engine = makeEngine(sid: sid, subtune: subtune, sampleRate: sampleRate, clockMode: clockMode, mix: mix)
            try engine.seekCancellable(seconds: seconds) { try Task.checkCancellation() }
            return engine
        }

        public func setSubtune(sub: Int) {
            guard sub >= 0 && sub < subtunesCount else { return }
            let wasSeeking = isPreparingSeek
            cancelSeekPreparation()
            playbackLoop.clear()
            cancelLoopPreparation()
            currentSubtune = sub
            elapsedSeconds = 0
            pendingSeekSeconds = nil
            visualFallback = .silent

            if let rate = renderer?.sampleRate, let sid = activeSid {
                let replacement = Self.makeRealtimeProcessor(
                    sid: sid, subtune: sub, sampleRate: rate,
                    clockMode: clockMode, mix: renderMix)
                replaceProcessor(replacement)
                if wasSeeking && isPlaying { startAudioEngine() }
            }
        }

        // Taktrate der UI-Aktualisierung setzen.
        //
        // Wozu: die Audioausgabe laeuft auf einem eigenen Realtime-Thread und ist
        // von diesem Timer voellig unabhaengig. Der Timer spiegelt nur Messwerte
        // ins UI. Auf iOS spielt die App im gesperrten Zustand weiter — dort waeren
        // 50 Aktualisierungen pro Sekunde fuer einen ausgeschalteten Bildschirm
        // unnoetige Arbeit. Die Frontends schalten deshalb bei unsichtbarer
        // Oberflaeche auf 1 s. Sichtbar reichen 0,1 s fuer Zeit und Scrubber;
        // Oszilloskop und Analyse lesen ihre Werte in eigenen Zeichenplaenen.
        //
        // Bewusst nicht "aus": die verstrichene Zeit wird auch im Hintergrund
        // gebraucht — fuer Auto-Next und fuer die Anzeige auf dem Sperrbildschirm.
        //
        public func setUIUpdateInterval(_ seconds: TimeInterval) {
            let clamped = (seconds.isFinite && seconds > 0) ? seconds : 0.1
            guard clamped != uiUpdateInterval else { return }
            uiUpdateInterval = clamped
            // Laeuft gerade ein Timer, mit der neuen Taktrate neu aufsetzen.
            if uiUpdateTimer != nil {
                stopUIUpdates()
                startUIUpdates()
            }
        }

        private func startUIUpdates() {
            // Im .common-Modus in die RunLoop haengen, damit der Timer AUCH waehrend
            // eines Slider-Drags feuert. Slider-Tracking laeuft im Event-Tracking-Modus;
            // ein Timer im Default-Modus pausiert dann und das Oszilloskop wuerde beim
            // Ziehen des Volume-/Positions-Reglers einfrieren.
            stopUIUpdates()
            let timer = Timer(timeInterval: uiUpdateInterval, repeats: true) { [weak self] timer in
                guard let self else {
                    timer.invalidate()
                    return
                }
                Task { @MainActor in
                    self.updateUI()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            uiUpdateTimer = timer
        }

        private func stopUIUpdates() {
            uiUpdateTimer?.invalidate()
            uiUpdateTimer = nil
        }

        /// Der aktuelle Anzeigestand der drei Stimmen eines Chips, an SwiftUI vorbei.
        ///
        /// Gedacht fuer Ansichten, die ohnehin in ihrem eigenen Takt zeichnen (die
        /// Oszilloskope). Sie holen sich den Stand beim Zeichnen ab, statt ihn sich
        /// 50-mal je Sekunde zustellen zu lassen — siehe die Begruendung oben bei
        /// den Anzeigewerten.
        public func currentVisuals(chip: Int = 0) -> VoiceVisuals {
            let b = currentVisualSnapshot().chip(chip)
            return VoiceVisuals(
                envelopes: [b.envelopes.0, b.envelopes.1, b.envelopes.2],
                frequencies: [b.frequencies.0, b.frequencies.1, b.frequencies.2],
                gates: [b.gates.0, b.gates.1, b.gates.2],
                waveforms: [b.waveforms.0, b.waveforms.1, b.waveforms.2],
                pulsewidths: [b.pulsewidths.0, b.pulsewidths.1, b.pulsewidths.2])
        }

        private func updateUI() {
            guard seekTask == nil else { return }
            // Nur noch die Spielzeit geht durch SwiftUI — und auch die nur, wenn
            // sie sich um mindestens ein Zehntel geaendert hat. Der Zeitanzeige und
            // dem Positionsregler genuegt das; jede Zuweisung wirft sonst den
            // Rumpf der Oberflaeche neu auf.
            let playtime = currentVisualSnapshot().playtime
            if abs(playtime - elapsedSeconds) >= 0.1 || playtime == 0.0 {
                self.elapsedSeconds = playtime
            }
        }
    }
#endif
