#if canImport(AVFoundation)
    import AVFoundation
    import CRealtimeAudio

    /// Ein Schreiber und ein Leser tauschen jeweils ihren eigenen Platz mit dem
    /// Mittelplatz. Das gesetzte Bit markiert einen neuen Wert. Der Schreiber darf
    /// Zwischenstände überschreiben. Den Platz des Lesers erhält er frühestens
    /// beim nächsten Lesewechsel zurück.
    final class RealtimeTripleBuffer<Value: Sendable>: @unchecked Sendable {
        private static var dirty: UInt32 { 4 }
        private static var indexMask: UInt32 { 3 }

        private let slots: UnsafeMutablePointer<Value>
        private let middle: OpaquePointer
        private var writeIndex: UInt32 = 0
        private var readIndex: UInt32 = 2

        init(_ initialValue: Value) {
            slots = .allocate(capacity: 3)
            slots.initialize(repeating: initialValue, count: 3)
            guard let middle = sid_atomic_slot_create(1) else {
                preconditionFailure("Could not allocate audio handoff index")
            }
            self.middle = middle
        }

        deinit {
            slots.deinitialize(count: 3)
            slots.deallocate()
            sid_atomic_slot_destroy(middle)
        }

        func write(_ value: Value) {
            slots[Int(writeIndex)] = value
            writeIndex = sid_atomic_slot_exchange(middle, writeIndex | Self.dirty) & Self.indexMask
        }

        func read() -> Value {
            if sid_atomic_slot_load(middle) & Self.dirty != 0 {
                readIndex = sid_atomic_slot_exchange(middle, readIndex) & Self.indexMask
            }
            return slots[Int(readIndex)]
        }
    }

    /// Der Callback erhält den Emulator erst nach Aufbau oder Seek. Danach
    /// greift ausschließlich der Callback auf den DSP zu. Der MainActor behält
    /// Referenzen nur zur Veröffentlichung und Lebensdauerverwaltung.
    final class RealtimeSIDProcessor: @unchecked Sendable {
        fileprivate let engine: SidEngineState
        let clockMode: SidClockMode
        let initialVisuals: SidVisuals

        init(engine: sending SidEngineState, clockMode: SidClockMode) {
            engine.makeRenderBuffersUnique()
            self.initialVisuals = engine.getChannelsData()
            self.engine = engine
            self.clockMode = clockMode
        }
    }

    /// Renderpfad für Apps und Quick Look. AVAudioEnginePCMSink gibt dagegen
    /// fremde, interleavte PCM-Quellen aus und verwaltet deren Ende.
    final class RealtimeSIDRender: @unchecked Sendable {
        struct Mix: Equatable, Sendable {
            let model: Double?
            let muteMask: UInt16
            let filterEnabled: Bool

            init(model: Int?, muted: [Bool], filterEnabled: Bool) {
                self.model = model.map(Double.init)
                self.muteMask = muted.enumerated().reduce(0) { mask, channel in
                    channel.element ? mask | (1 << channel.offset) : mask
                }
                self.filterEnabled = filterEnabled
            }
        }

        struct Controls: Sendable {
            var processor: RealtimeSIDProcessor
            var mix: Mix
            var loop: ViciousProcessor.PreparedLoop?
            var fade: PlaybackFadeEnvelope
            var processorVersion: UInt64 = 0
            var fadeVersion: UInt64 = 0
        }

        struct Visuals: Sendable {
            let processorVersion: UInt64
            let value: SidVisuals
        }

        let sampleRate: Double
        private let controls: RealtimeTripleBuffer<Controls>
        private let visuals: RealtimeTripleBuffer<Visuals>

        // Nur ein Audiocallback greift auf diese Werte zu.
        private var activeProcessorVersion: UInt64?
        private var activeFadeVersion: UInt64?
        private var activeMix: Mix?
        private var visualizerFrames = 0

        init(sampleRate: Double, controls: Controls) {
            self.sampleRate = sampleRate
            self.controls = RealtimeTripleBuffer(controls)
            self.visuals = RealtimeTripleBuffer(
                Visuals(
                    processorVersion: controls.processorVersion,
                    value: controls.processor.initialVisuals
                ))
        }

        @MainActor func publish(_ value: Controls) { controls.write(value) }
        @MainActor func currentVisuals() -> Visuals { visuals.read() }

        func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frameCount: Int) {
            // Der Triple Buffer hält Processor und Loop während des gesamten
            // Aufrufs fest. Der MainActor gibt den alten Platz später wieder frei.
            let value = controls.read()
            let engine = value.processor.engine
            let processorChanged = activeProcessorVersion != value.processorVersion
            if processorChanged || activeMix != value.mix {
                engine.setModelOverride(value.mix.model)
                engine.setMutedChannels(mask: value.mix.muteMask)
                engine.setFilterEnabled(value.mix.filterEnabled)
                activeMix = value.mix
            }
            if processorChanged || activeFadeVersion != value.fadeVersion {
                engine.setFadeEnvelope(value.fade, hasLoop: value.loop != nil)
                activeFadeVersion = value.fadeVersion
            }
            activeProcessorVersion = value.processorVersion

            engine.renderStereo(left: left, right: right, frameCount: frameCount, loop: value.loop)
            visualizerFrames += frameCount
            if processorChanged || visualizerFrames >= 1024 {
                visualizerFrames = 0
                visuals.write(Visuals(processorVersion: value.processorVersion, value: engine.getChannelsData()))
            }
        }
    }
#endif
