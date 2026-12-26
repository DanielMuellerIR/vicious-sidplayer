import Foundation

/// Beschreibt das Audio-Format, in dem ein Sink Samples entgegennimmt.
public struct PCMFormat: Sendable, Equatable {
    /// Abtastrate in Hz (z. B. 44100).
    public let sampleRate: Double
    /// Anzahl Kanaele (1 = mono, 2 = stereo).
    public let channels: Int

    public init(sampleRate: Double = 44100.0, channels: Int = 2) {
        self.sampleRate = sampleRate
        self.channels = channels
    }
}

/// Fehler, die beim Oeffnen oder Bespielen einer Audio-Ausgabe auftreten koennen.
public enum PCMSinkError: Error, LocalizedError {
    /// Das Audio-Geraet liess sich nicht oeffnen (belegt, nicht vorhanden, keine Rechte).
    case deviceUnavailable(String)
    /// Das gewuenschte Format akzeptiert die Hardware nicht.
    case unsupportedFormat(PCMFormat)
    /// Schreib-/Lesefehler waehrend der Wiedergabe.
    case ioFailure(String)
    /// Aufruf passt nicht zum Lebenszyklus — z. B. `start()` auf einem Sink, der
    /// schon laeuft. Das ist ein Programmierfehler, kein Umweltproblem.
    case invalidState(String)

    public var errorDescription: String? {
        switch self {
        case .deviceUnavailable(let detail):
            return String(format: CoreLocalization.string("Audio-Ausgabe nicht verfügbar: %@"), detail)
        case .unsupportedFormat(let format):
            // String(Double) gibt auch ungültige Raten (NaN, unendlich, außerhalb von Int) unverändert wieder.
            return String(
                format: CoreLocalization.string("Audio-Format nicht unterstützt: %@ Hz, %lld Kanäle"),
                String(format.sampleRate), Int64(format.channels))
        case .ioFailure(let detail):
            return String(format: CoreLocalization.string("Audio-Ausgabefehler: %@"), detail)
        case .invalidState(let detail):
            return String(
                format: CoreLocalization.string("Ungültiger Zustandswechsel der Audio-Ausgabe: %@"), detail)
        }
    }
}

/// Ende, manueller Stopp und Ausgabefehler führen zu verschiedenen CLI-Exitcodes.
public enum PCMSinkFinishReason: Sendable, Equatable {
    /// Der Renderblock lieferte weniger Frames als angefordert: regulaeres Ende.
    case sourceFinished
    /// `stop()` wurde gerufen.
    case stopped
    /// Der Empfaenger der Ausgabe ist weggefallen — bei einer Pipe der Normalfall
    /// (`… | head`, aplay beendet). Bewusst KEIN Fehler: wer nach stdout schreibt,
    /// darf daran nicht scheitern.
    case outputClosed
    /// Echter Ausgabefehler waehrend der Wiedergabe.
    case failed(String)
    /// `start()` wurde nie gerufen — es gab nichts zu warten.
    case notStarted
}

/// Füllt interleaved Float-Samples im Bereich −1…1. Ein Stereoframe belegt
/// zwei Werte, links und rechts. Weniger gefüllte Frames signalisieren Ende.
/// Der Callback läuft auf dem Audiothread. Speicherallokation, blockierende
/// Sperren, Datei-I/O und Logging können dort die Audiofrist überschreiten.
public typealias PCMRenderBlock = @Sendable (UnsafeMutableBufferPointer<Float>, Int) -> Int

/// Backend für bereits gemischte PCM-Samples. Pause hält die Ausgabe offen,
/// Stopp beendet sie. Die Quelle besitzt Lautstärke und Emulationszustand.
public protocol PCMSink: AnyObject, Sendable {
    /// Das Format, in dem dieser Sink Samples erwartet.
    var format: PCMFormat { get }

    /// Laeuft gerade Wiedergabe (nicht pausiert, nicht gestoppt)?
    var isRunning: Bool { get }

    /// Oeffnet die Ausgabe und beginnt, `render` um Samples zu bitten.
    ///
    /// - Throws: `PCMSinkError.invalidState`, wenn der Sink nicht frisch ist
    ///   (laeuft, pausiert oder bereits gestoppt). Ein Sink ist Einweg: nach
    ///   `stop()` wird nicht wieder gestartet, sondern ein neuer gebaut. Das haelt
    ///   den Zustandsautomaten klein und entspricht dem, was die Audio-APIs
    ///   darunter ohnehin bevorzugen.
    func start(render: @escaping PCMRenderBlock) throws

    /// Haelt die Wiedergabe an; der Sink bleibt geoeffnet und `resume()` macht weiter.
    /// Auf einem nicht laufenden Sink wirkungslos (kein Fehler).
    func pause() throws

    /// Setzt nach `pause()` fort. Auf einem nicht pausierten Sink wirkungslos.
    func resume() throws

    /// Beendet die Wiedergabe und gibt das Geraet frei. Mehrfacher Aufruf ist
    /// harmlos.
    func stop()

    /// Blockiert, bis die Wiedergabe endet, und sagt, warum sie endete.
    /// Fuer CLI-Wiedergabe gedacht, die nicht von selbst eine RunLoop hat.
    /// Mehrfacher Aufruf liefert denselben Grund erneut.
    @discardableResult
    func waitUntilFinished() -> PCMSinkFinishReason
}
