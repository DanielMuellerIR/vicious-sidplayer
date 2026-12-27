import Foundation
#if os(Windows)
    import WinSDK
#elseif canImport(Glibc)
    import Glibc
#else
    import Darwin
#endif

// ============================================================================
// StdoutPCMSink — Audio-Ausgabe als rohes PCM auf stdout.
//
// WARUM es das gibt
// -----------------
// Der kleinste gemeinsame Nenner jeder Plattform ist eine Pipe. Wer keine
// Audio-Bibliothek anbinden will (oder kann), schiebt die Samples einfach an ein
// Programm, das schon weiss, wie man eine Soundkarte bedient:
//
//   Linux: vicious-sid tune.sid --stdout | aplay -f S16_LE -r 44100 -c 2
//   macOS: vicious-sid tune.sid --stdout | ffplay -f s16le -ar 44100 -ac 2 -i -
//
// Deshalb baut hier nichts auf plattformspezifische Frameworks auf — nur
// Foundation. Dieselbe Datei uebersetzt auf macOS und Linux.
//
// Das Format: s16le
// -----------------
// „s16le" heisst: 16-Bit-Ganzzahlen mit Vorzeichen (signed), little-endian, und
// bei Stereo interleaved (L, R, L, R, …). Das ist das Standard-Rohformat, das
// aplay/ffplay ohne Header erwarten — eine Pipe hat ja keinen WAV-Kopf.
//
// Kein Echtzeit-Thread
// --------------------
// Anders als bei einem echten Audio-Backend gibt es hier keinen Realtime-Thread:
// Der Sink zieht in einem eigenen, ganz normalen Thread Samples und schreibt sie
// in die Pipe. Das Tempo bestimmt der Empfaenger — aplay liest nur so schnell,
// wie die Soundkarte spielt, und blockiert dazwischen. Dieses Blockieren ist die
// Taktbremse, die aus dem Renderer Echtzeit macht.
// ============================================================================

public final class StdoutPCMSink: PCMSink, @unchecked Sendable {

    /// Zustand der Wiedergabe. Bewusst identisch zum Vertrag in `PCMSink`:
    /// `pause()` haelt nur an, `stop()` beendet endgueltig.
    private enum State {
        case idle  // start() wurde noch nicht gerufen
        case running  // Pump-Thread schreibt Samples
        case paused  // Pump-Thread wartet, Ausgabe bleibt offen
        case stopped  // endgueltig beendet (durch stop() oder Quellen-Ende)
    }

    public let format: PCMFormat

    /// Wie viele Frames pro Schreibvorgang gebuendelt werden. Groesser = weniger
    /// write()-Aufrufe, aber traegere Reaktion auf stop(); 4096 Frames sind bei
    /// 44,1 kHz rund 93 ms und damit ein guter Kompromiss.
    private let blockFrames: Int

    /// Ziel der Ausgabe. Als Property gehalten, damit Tests spaeter eine Datei
    /// oder eine Pipe unterschieben koennen, ohne die Klasse anzufassen.
    private let output: FileHandle

    // Eine einzige NSCondition schuetzt ALLE veraenderlichen Felder unten und
    // dient gleichzeitig als Warteplatz fuer pause() und waitUntilFinished().
    // „Condition" = Lock + Wartezimmer: wer wartet, gibt das Lock ab und wird
    // durch broadcast() wieder geweckt. Weil jeder Zugriff auf state/finished
    // ueber dieses Lock laeuft, gibt es kein Datenrennen — nur deshalb ist das
    // `@unchecked Sendable` oben ehrlich und kein Trick.
    private let condition = NSCondition()
    private var state: State = .idle
    private var finished = false
    private var worker: Thread?
    #if os(Windows)
        private var writingThread: HANDLE?
    #endif
    /// Warum die Wiedergabe endete — wird genau einmal gesetzt (der erste Grund
    /// gewinnt) und von waitUntilFinished() zurueckgegeben.
    private var finishReason: PCMSinkFinishReason = .notStarted

    /// - Parameters:
    ///   - format: Samplerate und Kanalzahl, in denen der Renderblock liefert.
    ///     Achtung: Eine Pipe traegt diese Information NICHT mit — der Empfaenger
    ///     (aplay/ffplay) muss dieselben Werte auf der Kommandozeile bekommen.
    ///   - blockFrames: Frames pro Schreibvorgang.
    ///   - output: Zieldatei-Handle; Standard ist stdout.
    public init(
        format: PCMFormat = PCMFormat(),
        blockFrames: Int = 4096,
        output: FileHandle = FileHandle.standardOutput
    ) {
        self.format = format
        self.blockFrames = max(1, blockFrames)
        self.output = output
    }

    public var isRunning: Bool {
        condition.lock()
        defer { condition.unlock() }
        return state == .running
    }

    // MARK: - Lebenszyklus

    public func start(render: @escaping PCMRenderBlock) throws {
        condition.lock()
        guard state == .idle else {
            condition.unlock()
            // Ein Sink ist Einweg (siehe Protokoll-Doku): laeuft er schon oder ist
            // er durch, wird nicht erneut gestartet, sondern ein neuer gebaut.
            throw PCMSinkError.invalidState(CoreLocalization.string("StdoutPCMSink wurde bereits gestartet."))
        }
        state = .running
        finished = false
        condition.unlock()

        // Stirbt der Empfaenger der Pipe (aplay beendet sich, Nutzer drueckt
        // Strg-C im nachgeschalteten Programm), schickt der Kernel beim naechsten
        // write() ein SIGPIPE — und dessen Standardverhalten ist: Prozess sofort
        // toeten. Ignorieren wir das Signal, liefert write() stattdessen den
        // Fehler EPIPE zurueck, den wir unten als ganz normales Ende behandeln
        // koennen. Das ist prozessweit und genau das, was jedes CLI-Werkzeug tut,
        // das nach stdout schreibt; es passiert erst hier und nicht schon beim
        // Erzeugen des Sinks, damit die GUI-App davon nie beruehrt wird.
        #if !os(Windows)
            signal(SIGPIPE, SIG_IGN)
        #endif

        // Bewusst starke Referenz auf self: Der Thread haelt den Sink am Leben,
        // bis er fertig ist. Mit [weak self] koennte der Sink verschwinden und
        // waitUntilFinished() wuerde nie geweckt.
        let thread = Thread { self.pump(render: render) }
        thread.name = "StdoutPCMSink"
        thread.qualityOfService = .userInitiated

        condition.lock()
        worker = thread
        condition.unlock()

        thread.start()
    }

    public func pause() throws {
        condition.lock()
        defer { condition.unlock() }
        guard state == .running else { return }
        state = .paused
        condition.broadcast()
    }

    public func resume() throws {
        condition.lock()
        defer { condition.unlock() }
        guard state == .paused else { return }
        state = .running
        // Weckt den Pump-Thread, der in seiner Warteschleife haengt.
        condition.broadcast()
    }

    public func stop() {
        condition.lock()
        if state == .idle {
            // Nie gestartet: Es gibt keinen Thread, der `finished` setzen koennte.
            // Also gleich hier markieren, sonst wartet waitUntilFinished() ewig.
            finished = true
            finishReason = .notStarted
        } else if !finished {
            finishReason = .stopped
        }
        state = .stopped
        #if os(Windows)
            // Eine volle synchrone Pipe wartet unbegrenzt. Der Worker kann gerade
            // erst in WriteFile eintreten. Bis zu seiner Rückmeldung erneut wecken.
            while let handle = writingThread {
                _ = CancelSynchronousIo(handle)
                _ = condition.wait(until: Date(timeIntervalSinceNow: 0.01))
            }
        #endif
        // Weckt sowohl einen pausierten Pump-Thread (der dann abbricht) als auch
        // alle Warter in waitUntilFinished().
        condition.broadcast()
        condition.unlock()
    }

    @discardableResult
    public func waitUntilFinished() -> PCMSinkFinishReason {
        condition.lock()
        defer { condition.unlock() }
        // Nie gestartet: nichts zu warten. Sonst blockieren, bis der Pump-Thread
        // `finished` gesetzt hat — das tut er beim Quellen-Ende, beim Schreibfehler
        // und nach stop().
        while !finished && state != .idle {
            condition.wait()
        }
        return finishReason
    }

    // MARK: - Pump-Thread

    /// Die Schleife, die Samples zieht, wandelt und schreibt. Laeuft auf einem
    /// eigenen Thread, nicht in Echtzeit — hier darf also alloziert und blockiert
    /// werden. Die Puffer werden trotzdem einmal vorab angelegt, weil es nichts
    /// kostet und pro Block eine Allokation spart.
    private func pump(render: PCMRenderBlock) {
        let channels = max(1, format.channels)

        // Zwischenpuffer fuer die Float-Samples, die der Renderblock liefert.
        // Groesse: Frames * Kanaele, weil interleaved (siehe PCMSink-Kommentar).
        let floatBuffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: blockFrames * channels)
        floatBuffer.initialize(repeating: 0.0)
        defer { floatBuffer.deallocate() }

        // Zielpuffer fuer die fertigen 16-Bit-Werte.
        var pcm = [Int16](repeating: 0, count: blockFrames * channels)

        // Warum die Schleife am Ende verlassen wurde. Vorbelegt mit dem Normalfall;
        // jeder Ausstieg unten setzt den passenden Grund.
        var reason: PCMSinkFinishReason = .sourceFinished

        while true {
            // 1) Zustand pruefen: pausiert = schlafen legen, gestoppt = raus.
            condition.lock()
            while state == .paused {
                condition.wait()
            }
            let isStopped = (state == .stopped)
            condition.unlock()
            if isStopped {
                reason = .stopped
                break
            }

            // 2) Nachschub holen. Der Renderblock darf weniger liefern als
            //    angefordert — das heisst „Quelle erschoepft".
            let filled = min(max(0, render(floatBuffer, blockFrames)), blockFrames)

            // 3) Float (-1…1) nach Int16 wandeln, hart geclippt — dasselbe Muster
            //    wie im WAV-Export (WavRenderer.swift). „Hart geclippt" heisst:
            //    Werte ausserhalb -1…1 werden auf die Grenze gekappt statt
            //    umzulaufen (ein Ueberlauf klaenge wie ein lautes Knacken).
            let sampleCount = filled * channels
            if sampleCount > 0 {
                for i in 0..<sampleCount {
                    let clipped = max(-1.0, min(1.0, floatBuffer[i]))
                    // `.littleEndian` explizit: Auf x86 und Apple Silicon ist das
                    // ein No-Op, auf einer Big-Endian-Maschine dreht es die Bytes.
                    // Das Array liegt danach in jedem Fall als s16le-Bytestrom im
                    // Speicher — genau das, was aplay/ffplay lesen wollen.
                    pcm[i] = Int16(clipped * 32767.0).littleEndian
                }
                if let writeFailure = writePCM(pcm, sampleCount: sampleCount) {
                    // Schreibfehler (typisch: EPIPE, weil aplay weg ist). Das ist
                    // kein Grund zum Absturz — die Wiedergabe ist schlicht vorbei.
                    reason = writeFailure
                    break
                }
            }

            // 4) Weniger Frames als angefordert: Rest ist oben schon rausgeschrieben,
            //    jetzt sauber beenden.
            if filled < blockFrames {
                reason = .sourceFinished
                break
            }
        }

        finish(reason: reason)
    }

    /// Schreibt `sampleCount` Int16-Werte als Rohbytes.
    /// Rueckgabe `nil` heisst „alles gut"; sonst der Grund, aus dem die Wiedergabe
    /// endet.
    private func writePCM(_ pcm: [Int16], sampleCount: Int) -> PCMSinkFinishReason? {
        return pcm.withUnsafeBytes { raw -> PCMSinkFinishReason? in
            guard let base = raw.baseAddress else { return nil }
            #if os(Windows)
                let handle = output._handle
                guard let thread = OpenThread(DWORD(THREAD_TERMINATE), false, GetCurrentThreadId()) else {
                    return .failed("OpenThread (Win32 \(GetLastError()))")
                }
                defer { CloseHandle(thread) }
            #else
                let descriptor = output.fileDescriptor
            #endif
            var offset = 0
            let byteCount = sampleCount * MemoryLayout<Int16>.size
            while offset < byteCount {
                condition.lock()
                let stopped = state == .stopped
                condition.unlock()
                if stopped { return .stopped }
                #if os(Windows)
                    // Die Windows-Textausgabe würde Zeilenenden in PCM-Daten verändern.
                    var written: DWORD = 0
                    condition.lock()
                    guard state != .stopped else {
                        condition.unlock()
                        return .stopped
                    }
                    writingThread = thread
                    condition.unlock()
                    let success = WriteFile(handle, base.advanced(by: offset), DWORD(byteCount - offset), &written, nil)
                    let code = GetLastError()
                    condition.lock()
                    writingThread = nil
                    condition.broadcast()
                    condition.unlock()
                    guard success else {
                        switch code {
                        case DWORD(ERROR_BROKEN_PIPE), DWORD(ERROR_NO_DATA), DWORD(ERROR_PIPE_NOT_CONNECTED):
                            return .outputClosed
                        default: return .failed("WriteFile (Win32 \(code))")
                        }
                    }
                    let count = Int(written)
                #else
                    var pollFD = pollfd(fd: descriptor, events: Int16(POLLOUT), revents: 0)
                    let ready = poll(&pollFD, 1, 50)
                    if ready == 0 || (ready < 0 && errno == EINTR) { continue }
                    if ready < 0 { return .failed(String(cString: strerror(errno))) }
                    // <= POSIX-Mindestwert von PIPE_BUF: Nach POLLOUT passt der
                    // ganze atomare Block. Eine volle Pipe blockiert so nie Stop.
                    let count = write(descriptor, base.advanced(by: offset), min(512, byteCount - offset))
                    if count < 0 {
                        if errno == EINTR || errno == EAGAIN { continue }
                        return errno == EPIPE ? .outputClosed : .failed(String(cString: strerror(errno)))
                    }
                #endif
                if count == 0 { return .failed(CoreLocalization.string("Die Ausgabe nimmt keine Daten an.")) }
                offset += count
            }
            return nil
        }
    }

    /// Markiert das Ende und weckt alle, die in `waitUntilFinished()` warten.
    /// Der ERSTE Grund gewinnt: laeuft die Quelle gerade aus, waehrend jemand
    /// stop() ruft, bleibt es beim regulaeren Ende.
    private func finish(reason: PCMSinkFinishReason) {
        condition.lock()
        if !finished {
            finished = true
            if finishReason != .stopped { finishReason = reason }
        }
        state = .stopped
        worker = nil
        condition.broadcast()
        condition.unlock()
    }
}
