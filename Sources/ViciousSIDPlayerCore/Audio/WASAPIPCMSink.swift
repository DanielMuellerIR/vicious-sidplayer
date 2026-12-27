// Adaptiert aus Savage Mod Player (Daniel Müller, WTFPL).
#if os(Windows)
    import CWASAPI
    import Foundation

    /// Ereignisgesteuerte Float-PCM-Ausgabe am Windows-Standardgerät.
    public final class WASAPIPCMSink: PCMSink, @unchecked Sendable {
        private enum State {
            case idle
            case started(OpaquePointer)
            case finished(PCMSinkFinishReason)
        }

        private final class RenderContext: Sendable {
            let channels: Int
            let render: PCMRenderBlock

            init(channels: Int, render: @escaping PCMRenderBlock) {
                self.channels = channels
                self.render = render
            }
        }

        public let format: PCMFormat

        // Der Lock schützt nur die Veröffentlichung des nativen Handles. Der
        // Wiedergabethread und seine Renderfunktion greifen nicht auf ihn zu.
        private let lifecycle = NSLock()
        private var state: State = .idle

        private let pauseOnChange: Bool

        public init(format: PCMFormat = PCMFormat(), pauseOnDeviceChange: Bool = false) {
            self.pauseOnChange = pauseOnDeviceChange
            self.format = format
        }

        deinit {
            if case .started(let handle) = state {
                vicious_wasapi_destroy(handle)
            }
        }

        /// Die Frequenz des aktuellen Windows-Mixformats. Falls kein Standardgerät
        /// erreichbar ist, bleibt die Vorgabe des Replayers bei 44,1 kHz.
        public static func hardwareFormat(channels: Int = 2) -> PCMFormat {
            let rate = defaultMixRate()
            return PCMFormat(sampleRate: rate == 0 ? 44_100 : Double(rate), channels: channels)
        }

        static func defaultMixRate() -> UInt32 { vicious_wasapi_mix_rate() }

        public var isPaused: Bool {
            guard case .started(let handle) = lifecycle.withLock({ state }) else { return false }
            return vicious_wasapi_is_paused(handle) != 0
        }

        public var emptyBufferCount: UInt32 {
            guard case .started(let handle) = lifecycle.withLock({ state }) else { return 0 }
            return vicious_wasapi_empty_buffers(handle)
        }

        public var isRunning: Bool {
            guard case .started(let handle) = lifecycle.withLock({ state }) else { return false }
            return vicious_wasapi_is_running(handle) != 0
        }

        public func start(render: @escaping PCMRenderBlock) throws {
            let handle = try lifecycle.withLock {
                guard case .idle = state else {
                    throw PCMSinkError.invalidState(
                        (CoreLocalization.languageCode == "de"
                            ? "WASAPIPCMSink wurde bereits gestartet oder gestoppt."
                            : "WASAPIPCMSink has already been started or stopped."))
                }
                guard (1...2).contains(format.channels),
                    let rate = UInt32(exactly: format.sampleRate),
                    rate > 0, rate <= UInt32.max / UInt32(format.channels * MemoryLayout<Float>.size)
                else {
                    let error = PCMSinkError.unsupportedFormat(format)
                    state = .finished(.failed(error.localizedDescription))
                    throw error
                }

                var status: Int32 = 0
                let context = Unmanaged.passRetained(RenderContext(channels: format.channels, render: render))
                guard
                    let handle = vicious_wasapi_create(
                        rate, UInt16(format.channels), pauseOnChange ? 1 : 0,
                        { rawContext, samples, frames in
                            let context = Unmanaged<RenderContext>.fromOpaque(rawContext!).takeUnretainedValue()
                            let frameCount = Int(frames)
                            let buffer = UnsafeMutableBufferPointer(
                                start: samples, count: frameCount * context.channels)
                            return UInt32(clamping: min(context.render(buffer, frameCount), frameCount))
                        }, context.toOpaque(),
                        { rawContext in
                            Unmanaged<RenderContext>.fromOpaque(rawContext!).release()
                        }, &status)
                else {
                    context.release()
                    let error = openingError(status)
                    state = .finished(.failed(error.localizedDescription))
                    throw error
                }
                state = .started(handle)
                return handle
            }

            // Der Worker kann während des Starts bereits rendern. Beim Warten ist
            // das Handle für einen gleichzeitigen stop()-Aufruf erreichbar.
            let status = vicious_wasapi_wait_start(handle)
            if status < 0 { throw openingError(status) }
        }

        public func pause() throws {
            if case .started(let handle) = lifecycle.withLock({ state }) {
                vicious_wasapi_set_paused(handle, 1)
            }
        }

        public func resume() throws {
            if case .started(let handle) = lifecycle.withLock({ state }) {
                vicious_wasapi_set_paused(handle, 0)
            }
        }

        public func stop() {
            let current = lifecycle.withLock {
                if case .idle = state { state = .finished(.notStarted) }
                return state
            }
            if case .started(let handle) = current { vicious_wasapi_stop(handle) }
        }

        @discardableResult
        public func waitUntilFinished() -> PCMSinkFinishReason {
            switch lifecycle.withLock({ state }) {
            case .idle:
                return .notStarted
            case .finished(let reason):
                return reason
            case .started(let handle):
                var status: Int32 = 0
                switch vicious_wasapi_wait(handle, &status) {
                case ViciousWASAPINotFinished:
                    return .notStarted
                case ViciousWASAPISourceFinished:
                    return .sourceFinished
                case ViciousWASAPIStopped:
                    return .stopped
                case ViciousWASAPIFailed:
                    let startupStatus = vicious_wasapi_wait_start(handle)
                    let error = startupStatus < 0 ? openingError(startupStatus) : Self.playbackError(status)
                    return .failed(error.localizedDescription)
                default:
                    return .failed(Self.playbackError(status).localizedDescription)
                }
            }
        }

        private func openingError(_ status: Int32) -> PCMSinkError {
            if vicious_wasapi_is_unsupported_format(status) != 0 {
                return .unsupportedFormat(format)
            }
            return .deviceUnavailable(
                (CoreLocalization.languageCode == "de"
                    ? "WASAPI konnte das Standardgerät nicht öffnen (\(Self.hexStatus(status)))."
                    : "WASAPI could not open the default device (\(Self.hexStatus(status)))."))
        }

        private static func playbackError(_ status: Int32) -> PCMSinkError {
            .ioFailure(
                (CoreLocalization.languageCode == "de"
                    ? "WASAPI-Wiedergabe fehlgeschlagen (\(hexStatus(status)))."
                    : "WASAPI playback failed (\(hexStatus(status)))."))
        }

        private static func hexStatus(_ status: Int32) -> String {
            "0x" + String(UInt32(bitPattern: status), radix: 16, uppercase: true)
        }
    }
#endif
