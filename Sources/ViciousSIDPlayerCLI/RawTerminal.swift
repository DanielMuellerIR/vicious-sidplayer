#if !os(Windows)
    import Foundation

    #if canImport(Glibc)
        import Glibc
    #else
        import Darwin
    #endif

    /// Externe Abbruchsignale gehen durch denselben Aufraeumweg wie die Taste q.
    /// Dispatch fuehrt den Swift-Code ausserhalb des POSIX-Signalhandlers aus.
    final class PlaybackSignals {
        private var sources: [DispatchSourceSignal] = []
        private var originals: [(Int32, (@convention(c) (Int32) -> Void)?)] = []

        init(stop: @escaping @Sendable () -> Void) {
            for number in [SIGINT, SIGTERM, SIGHUP] {
                let original = signal(number, SIG_IGN)
                originals.append((number, original))
                let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
                source.setEventHandler(handler: stop)
                source.resume()
                sources.append(source)
            }
        }

        func restore() {
            for source in sources { source.cancel() }
            sources.removeAll()
            for (number, original) in originals { signal(number, original) }
            originals.removeAll()
        }
    }

    /// Liest einzelne Tastendrücke aus dem Terminal. Diese Instanz gehört dem
    /// Thread der Tastaturschleife. Der Aufrufer stellt das Terminal per defer
    /// wieder her und behandelt Strg-C (Byte 0x03) als geordneten Abbruch.
    final class RawTerminal {
        private var original: termios?

        static var isInteractive: Bool {
            guard isatty(STDIN_FILENO) == 1 else { return false }
            let foreground = tcgetpgrp(STDIN_FILENO)
            // Ein PTY ohne steuerndes Terminal hat keine Hintergrund-Prozessgruppe.
            return foreground == -1 ? errno == ENOTTY : foreground == getpgrp()
        }

        /// Sichert die Terminaleinstellungen einmalig. stdin kann auch eine Pipe sein.
        func enter() {
            guard original == nil else { return }
            var current = termios()
            guard tcgetattr(STDIN_FILENO, &current) == 0 else { return }
            original = current

            // ISIG aus, damit Strg-C unserer Tastaturschleife das Aufräumen überlässt.
            let localFlagsToClear = tcflag_t(ECHO) | tcflag_t(ICANON) | tcflag_t(ISIG)
            current.c_lflag &= ~localFlagsToClear

            // c_cc ist in Swift ein Tupel. Das POSIX-Array kann über einen Zeiger
            // mit der plattformspezifischen Länge NCCS indiziert werden.
            withUnsafeMutablePointer(to: &current.c_cc) { ccTuplePointer in
                ccTuplePointer.withMemoryRebound(to: cc_t.self, capacity: Int(NCCS)) { controlChars in
                    controlChars[Int(VMIN)] = 0
                    controlChars[Int(VTIME)] = 1  // Nach 100 ms kann die Schleife die Spielzeit aktualisieren.
                }
            }

            // TCSAFLUSH verwirft Tastendrücke, die vor dem Start im Puffer lagen.
            tcsetattr(STDIN_FILENO, TCSAFLUSH, &current)
        }

        func restore() {
            guard var saved = original else { return }
            original = nil
            tcsetattr(STDIN_FILENO, TCSAFLUSH, &saved)
        }

        /// Liest ein Byte. Mehrbyte-Sequenzen setzt der Aufrufer zusammen.
        func readKey() -> UInt8? {
            var byte: UInt8 = 0
            while true {
                let count = read(STDIN_FILENO, &byte, 1)
                if count == 1 { return byte }
                // EINTR unterbricht nur den Leseaufruf. Ein Timeout oder EOF liefert 0.
                if count < 0, errno == EINTR { continue }
                return nil
            }
        }
    }
#endif
