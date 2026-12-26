import Foundation
import ViciousSIDPlayerCore

// ============================================================================
// vicious-sid — der plattformuebergreifende CLI-Player.
//
// Laeuft auf macOS UND Linux. Das ist Absicht: so ist der Linux-Ausgabepfad
// schon auf dem Mac entwickel- und testbar, statt erst auf dem Zielrechner
// aufzufallen. Die Plattformweiche steckt vollstaendig in PCMSinkFactory —
// hier gibt es kein einziges #if os(...).
//
// Aufruf:
//   vicious-sid <datei.sid> [--subtune N] [--seconds S] [--wav <out.wav>] [--stdout]
//
// Ausgabe-Disziplin: stdout gehoert IMMER den Audiodaten (--stdout schreibt dort
// rohes PCM). Alles Menschenlesbare — Titel, Autor, Fortschritt, Fehler — geht
// nach stderr. Nur so bleibt `vicious-sid x.sid --stdout | aplay ...` sauber.
//
// Exit-Codes (fuer Skripte und Agenten):
//   0 = alles gut
//   1 = Argument- oder Parser-Fehler (die Datei ist kein brauchbares SID)
//   2 = I/O-Fehler (Datei nicht lesbar, Audio-Ausgabe kaputt, Platte voll)
// ============================================================================

let usage = CoreLocalization.string(
    """
    Aufruf: vicious-sid <datei.sid> [optionen]

    Optionen:
      --subtune N     Subtune N abspielen (0-basiert, Default: 0)
      --seconds S     Nach S Sekunden beenden (max. 3600; Default: endlos bzw. 180 bei --wav)
      --clock MODE    C64-Takt: auto, pal oder ntsc (Default: auto)
      --wav <datei>   Statt abzuspielen als WAV-Datei rendern (schneller als Echtzeit)
      --stdout        Rohes PCM (s16le, interleaved) nach stdout statt an die Soundkarte
      -h, --help      Diese Hilfe

    Tasten während der Wiedergabe (nur am Terminal):
      Leertaste       Pause / Weiter
      n / + / →       nächster Subtune
      p / - / ←       vorheriger Subtune
      q / Strg-C      beenden

    Beispiele:
      vicious-sid tune.sid --subtune 2
      vicious-sid tune.sid --stdout | aplay -f S16_LE -r 44100 -c 2      # Linux
      vicious-sid tune.sid --stdout | ffplay -f s16le -ar 44100 -ac 2 -i -   # macOS
      vicious-sid tune.sid --wav out.wav --seconds 30
    """)

/// Schreibt eine Meldung nach stderr — niemals nach stdout, dort liegen die Audiodaten.
func note(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

/// Bricht mit Meldung und Exit-Code ab.
func fail(_ message: String, code: Int32) -> Never {
    note(message)
    exit(code)
}

// MARK: - Argumente

var path: String?
var subtune = 0
var seconds: Double?
var wavPath: String?
var useStdout = false
var clockMode = SidClockMode.auto

var argIndex = 1
let args = CommandLine.arguments
while argIndex < args.count {
    let arg = args[argIndex]

    /// Holt den Wert hinter einer Option und meldet sauber, wenn er fehlt.
    func value(for option: String) -> String {
        guard argIndex + 1 < args.count else {
            fail(
                CoreLocalization.format("Fehler: %@ erwartet einen Wert.", option) + "\n\n" + usage,
                code: 1)
        }
        argIndex += 1
        return args[argIndex]
    }

    switch arg {
    case "-h", "--help":
        note(usage)
        exit(0)
    case "--subtune":
        let raw = value(for: "--subtune")
        guard let parsed = Int(raw), parsed >= 0 else {
            fail(
                CoreLocalization.format("Fehler: --subtune erwartet eine Zahl >= 0, bekam '%@'.", raw),
                code: 1)
        }
        subtune = parsed
    case "--seconds":
        let raw = value(for: "--seconds")
        guard let parsed = Double(raw),
            parsed.isFinite,
            parsed > 0,
            parsed <= WavRenderer.maximumDurationSeconds
        else {
            fail(
                CoreLocalization.format(
                    "Fehler: --seconds erwartet eine Zahl größer als 0 und höchstens %@, bekam '%@'.",
                    Int(WavRenderer.maximumDurationSeconds), raw),
                code: 1)
        }
        seconds = parsed
    case "--wav":
        wavPath = value(for: "--wav")
    case "--clock":
        let raw = value(for: "--clock")
        guard let parsed = SidClockMode(rawValue: raw.lowercased()) else {
            fail(CoreLocalization.string("Fehler: --clock erwartet auto, pal oder ntsc."), code: 1)
        }
        clockMode = parsed
    case "--stdout":
        useStdout = true
    default:
        guard !arg.hasPrefix("-") else {
            fail(
                CoreLocalization.format("Fehler: unbekannte Option '%@'.", arg) + "\n\n" + usage,
                code: 1)
        }
        if let previousPath = path {
            fail(
                CoreLocalization.format(
                    "Fehler: mehr als eine Datei angegeben ('%@' und '%@').",
                    previousPath, arg), code: 1)
        }
        path = arg
    }
    argIndex += 1
}

guard let sidPath = path else {
    fail(usage, code: 1)
}

// --wav rendert in eine Datei, --stdout schreibt in die Pipe. Beides zusammen
// waere zweideutig (welche Ausgabe gilt?) — lieber klar ablehnen als raten.
if wavPath != nil && useStdout {
    fail(CoreLocalization.string("Fehler: --wav und --stdout schließen sich gegenseitig aus."), code: 1)
}

// MARK: - Datei laden und parsen

let data: Data
do {
    data = try Data(contentsOf: URL(fileURLWithPath: sidPath))
} catch {
    // Datei nicht da/nicht lesbar ist ein Umweltproblem, kein Formatfehler.
    fail(
        CoreLocalization.format("Fehler: '%@' nicht lesbar — %@", sidPath, error.localizedDescription),
        code: 2)
}

let sid: SidFileData
do {
    sid = try SidParser.parse(data: data)
} catch {
    fail(
        CoreLocalization.format(
            "Fehler: '%@' ist keine gültige SID-Datei — %@", sidPath,
            error.localizedDescription), code: 1)
}

// Subtune-Nummer gegen die Datei pruefen, bevor irgendetwas klingt.
guard subtune < sid.metadata.subtunesCount else {
    fail(
        CoreLocalization.format(
            "Fehler: Subtune %@ gibt es nicht — die Datei hat %@ (0…%@).", subtune,
            sid.metadata.subtunesCount, sid.metadata.subtunesCount - 1),
        code: 1)
}

// Metadaten nach stderr (siehe Ausgabe-Disziplin oben).
note(CoreLocalization.format("Titel:    %@", sid.metadata.title))
note(CoreLocalization.format("Autor:    %@", sid.metadata.author))
note("Info:     \(sid.metadata.info)")
note(CoreLocalization.format("Subtune:  %@ von %@", subtune + 1, sid.metadata.subtunesCount))
note(CoreLocalization.format("Modell:   %@", sid.prefModel))
note(
    CoreLocalization.format(
        "Takt:     %@ (%@)", clockMode.resolve(sid.clockPreference).label,
        clockMode.rawValue))
for diagnostic in ViciousProcessor.loadDiagnostics(for: sid) {
    note(CoreLocalization.format("Warnung: %@", diagnostic))
}

// MARK: - WAV-Export

if let wavPath {
    let duration = seconds ?? 180.0
    do {
        try WavRenderer.render(
            sidFile: sid, subtune: subtune, seconds: duration,
            clockMode: clockMode,
            to: URL(fileURLWithPath: wavPath))
    } catch {
        fail(CoreLocalization.format("Fehler beim WAV-Export: %@", error.localizedDescription), code: 2)
    }
    note(CoreLocalization.format("WAV geschrieben: %@ (%@ s)", wavPath, Int(duration)))
    exit(0)
}

// MARK: - Wiedergabe

// Das Format zuerst bestimmen, DANN den Controller damit bauen — der Processor
// muss seine Samplerate von Anfang an kennen (siehe PCMSinkFactory.preferredFormat).
let format =
    useStdout
    ? PCMFormat(sampleRate: 44100.0, channels: 2)  // Pipe: wir geben die Rate vor
    : PCMSinkFactory.preferredFormat(channels: 2)

let sink: PCMSink =
    useStdout
    ? StdoutPCMSink(format: format)
    : PCMSinkFactory.makeDefault(format: format)

// Ab hier fasst niemand mehr Sink oder Processor direkt an — alles laeuft ueber
// den Controller. Tastatur und (auf Linux) MPRIS2 sind nur Bedienfelder davor.
let controller: PlayerController
do {
    controller = try PlayerController(
        sid: sid,
        sink: sink,
        format: format,
        startSubtune: subtune,
        seconds: seconds, clockMode: clockMode)
} catch {
    // Erreichbar ueber eine unbrauchbare Dauer und ueber ein Ausgabeformat, das
    // der Controller nicht bedienen kann — deshalb hier keine der beiden
    // Ursachen behaupten, sondern den Klartext des Fehlers zeigen.
    fail(
        CoreLocalization.format(
            "Fehler: Wiedergabe lässt sich nicht einrichten — %@",
            error.localizedDescription), code: 1)
}

if useStdout {
    note(
        CoreLocalization.format(
            "Ausgabe:  rohes PCM auf stdout (s16le, %@ Hz, %@ Kanäle)",
            Int(format.sampleRate), format.channels))
} else {
    note(
        CoreLocalization.format(
            "Ausgabe:  Soundkarte (%@ Hz, %@ Kanäle)", Int(format.sampleRate),
            format.channels))
}
note(
    seconds.map { CoreLocalization.format("Dauer:    %@ s", Int($0)) }
        ?? CoreLocalization.string("Dauer:    endlos (Strg-C beendet)"))

// MARK: - Tastatursteuerung

/// Nimmt den Endgrund vom Warte-Thread entgegen.
///
/// Warum ueberhaupt ein zweiter Thread: `waitUntilFinished()` blockiert bis zum
/// Ende des Stuecks. Wuerde der Haupt-Thread darin haengen, koennte er keine Tasten
/// lesen. Also wartet ein eigener Thread, und der Haupt-Thread pollt hier, ob schon
/// ein Grund vorliegt.
final class FinishBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: PCMSinkFinishReason?

    /// `nil` = laeuft noch.
    var reason: PCMSinkFinishReason? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func set(_ value: PCMSinkFinishReason) {
        lock.lock()
        stored = value
        lock.unlock()
    }
}

/// Spielt mit Tastatursteuerung und liefert den Endgrund.
///
/// Die Tastatur ist hier nur ein Bedienfeld: Sie sagt dem Controller, WAS
/// passieren soll, und weiss nicht, WIE. Genau deshalb kann auf Linux MPRIS2
/// parallel dasselbe tun, ohne dass sich die beiden ins Gehege kommen.
func runInteractive(controller: PlayerController) -> PCMSinkFinishReason {
    let signals = PlaybackSignals { controller.stop() }
    defer { signals.restore() }
    let box = FinishBox()
    let waiter = Thread { box.set(controller.waitUntilFinished()) }
    waiter.name = "vicious-sid.waiter"
    waiter.start()

    let terminal = RawTerminal()
    terminal.enter()
    // Egal wie diese Funktion verlassen wird: das Terminal MUSS zurueckgesetzt
    // werden, sonst bleibt die Shell des Nutzers ohne Echo und Zeilenpufferung
    // zurueck — also praktisch unbenutzbar.
    defer { terminal.restore() }

    /// Meldet den Subtune nach einem Wechsel. Die Nummer kommt vom Controller,
    /// nicht aus einer eigenen Zaehlung — sonst liefen Anzeige und Wirklichkeit
    /// auseinander, sobald MPRIS ebenfalls weiterschaltet.
    func reportSubtune() {
        guard controller.subtunesCount > 1 else {
            note(CoreLocalization.string("Diese Datei hat nur einen Subtune."))
            return
        }
        note("Subtune \(controller.currentSubtune + 1)/\(controller.subtunesCount)")
    }

    /// Fuehrt eine fertig erkannte Taste aus.
    func handle(_ key: TerminalKeyDecoder.Key) {
        switch key {
        case .byte(UInt8(ascii: " ")):
            controller.playPause()
            note(controller.state == .paused ? CoreLocalization.string("Pause.") : CoreLocalization.string("Weiter."))
        case .byte(UInt8(ascii: "n")), .byte(UInt8(ascii: "+")), .right:
            controller.next()
            reportSubtune()
        case .byte(UInt8(ascii: "p")), .byte(UInt8(ascii: "-")), .left:
            controller.previous()
            reportSubtune()
        case .byte(UInt8(ascii: "q")), .byte(0x03):
            // 0x03 ist Strg-C. Weil der Rohmodus ISIG abschaltet, kommt es als
            // ganz normales Byte herein statt als Signal — genau deshalb koennen
            // wir hier sauber aufraeumen, statt hart abgeschossen zu werden.
            controller.stop()
        default:
            // Oben, unten und alles Unbekannte: Es gibt hier nichts, was sie
            // sinnvoll tun koennten (der Controller kann weder springen noch
            // die Lautstaerke regeln).
            break
        }
    }

    // Solange kein Endgrund vorliegt: Tasten lesen. readKey() wartet hoechstens
    // ~100 ms und liefert dann nil — dadurch bleibt die Schleife reaktionsfaehig
    // und merkt auch, wenn das Stueck von selbst zu Ende geht.
    // Pfeiltasten senden drei Bytes (`0x1B [ C`). Der Decoder setzt sie wieder
    // zusammen; ohne ihn landete bei „links" ein „D" als Buchstabe hier unten.
    // Er steht im Core, weil ein ausfuehrbares Ziel nicht testbar ist.
    var keys = TerminalKeyDecoder()

    while box.reason == nil {
        guard let byte = terminal.readKey() else {
            // Nichts gekommen: Eine angefangene Escape-Sequenz gilt damit als
            // abgebrochen — sonst haenge ein einzelner Druck auf Escape ewig.
            if let key = keys.idleTimeout() { handle(key) }
            continue
        }
        guard let key = keys.feed(byte) else { continue }
        handle(key)
    }

    return box.reason ?? .stopped
}

func runPlayback(controller: PlayerController) -> Int32 {
    do {
        try controller.start()
    } catch {
        note(
            CoreLocalization.format(
                "Fehler: Audio-Ausgabe konnte nicht starten — %@",
                error.localizedDescription))
        return 2
    }

    // MPRIS2 anmelden, damit Medientasten und das Sound-Applet des Desktops den
    // Player finden. Nur auf Linux, und nur als Zugabe: klappt es nicht (kein
    // Session-Bus, etwa via SSH oder in einem Container), spielt der Player normal
    // weiter — dafuer ist es kein Grund abzubrechen.
    #if os(Linux)
        let mpris = MPRISServer(controller: controller)
        do {
            try mpris.start()
            note(CoreLocalization.string("MPRIS2:   angemeldet (Medientasten und Sound-Applet steuern mit)"))
        } catch {
            note(
                CoreLocalization.format(
                    "MPRIS2:   nicht verfügbar (%@) — Wiedergabe läuft trotzdem",
                    error.localizedDescription))
        }
        defer { mpris.stop() }
    #endif

    // Tastatursteuerung nur, wenn stdin wirklich an einem Terminal haengt. Laeuft das
    // CLI aus einem Skript oder mit umgeleiteter Eingabe, gibt es niemanden, der Tasten
    // druecken koennte — dann einfach warten.
    let finishReason: PCMSinkFinishReason
    if RawTerminal.isInteractive {
        note(CoreLocalization.string("Tasten:   [Leer] Pause · [n]/[p] oder [→]/[←] Subtune vor/zurück · [q] Ende"))
        finishReason = runInteractive(controller: controller)
    } else {
        finishReason = controller.waitUntilFinished()
    }

    // Den Grund in einen Exit-Code uebersetzen.
    switch finishReason {
    case .sourceFinished:
        note(CoreLocalization.string("Fertig."))
        return 0
    case .stopped:
        note(CoreLocalization.string("Abgebrochen."))
        return 0
    case .outputClosed:
        // Der Empfaenger der Pipe ist weg (aplay beendet, `| head`). Das ist bei
        // einem Programm, das nach stdout schreibt, voellig normal — kein Fehler.
        note(CoreLocalization.string("Ausgabe geschlossen."))
        return 0
    case .failed(let detail):
        note(CoreLocalization.format("Fehler während der Wiedergabe: %@", detail))
        return 2
    case .notStarted:
        note(CoreLocalization.string("Fehler: Wiedergabe lief nie an."))
        return 2
    }
}

exit(runPlayback(controller: controller))
