#if os(Windows)
    import Foundation
    import Synchronization
    import WinSDK

    /// Der Windows-Handler läuft auf einem Systemthread. Dort nur das Signal
    /// merken, die eigentliche Aufräumarbeit übernimmt die CLI.
    final class PlaybackSignals {
        private static let requested = Atomic(false)
        private static let handler: PHANDLER_ROUTINE = { event in
            guard event == DWORD(CTRL_C_EVENT) || event == DWORD(CTRL_BREAK_EVENT) else { return false }
            requested.store(true, ordering: .relaxed)
            return true
        }
        private let timer = DispatchSource.makeTimerSource()
        init(stop: @escaping @Sendable () -> Void) {
            SetConsoleCtrlHandler(Self.handler, true)
            timer.schedule(deadline: .now(), repeating: .milliseconds(50))
            timer.setEventHandler {
                if Self.requested.exchange(false, ordering: .relaxed) { stop() }
            }
            timer.resume()
        }
        func restore() {
            timer.cancel()
            SetConsoleCtrlHandler(Self.handler, false)
        }
    }

    /// ReadConsoleInputW braucht keinen geänderten Echo- oder Zeilenmodus.
    final class RawTerminal {
        static var isInteractive: Bool {
            var mode: DWORD = 0
            return GetConsoleMode(GetStdHandle(STD_INPUT_HANDLE), &mode)
        }
        func enter() {}
        func restore() {}
        func readKey() -> UInt8? {
            let input = GetStdHandle(STD_INPUT_HANDLE)
            guard WaitForSingleObject(input, 100) == WAIT_OBJECT_0 else { return nil }
            var record = INPUT_RECORD()
            var count: DWORD = 0
            guard ReadConsoleInputW(input, &record, 1, &count),
                count == 1, record.EventType == WORD(KEY_EVENT)
            else { return nil }
            let key = record.Event.KeyEvent
            guard key.bKeyDown == true else { return nil }
            switch key.wVirtualKeyCode {
            case WORD(VK_RIGHT): return UInt8(ascii: "+")
            case WORD(VK_LEFT): return UInt8(ascii: "-")
            default: return UInt8(exactly: key.uChar.UnicodeChar)
            }
        }
    }
#endif
