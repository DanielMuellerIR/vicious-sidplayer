import Foundation
import ViciousSIDPlayerCore

struct DesktopIPCInput {
    // readline blockiert auf der Pipe, während der MainActor weiter Audiozustände verarbeitet.
    private let queue = DispatchQueue(label: "vicious-sid.desktop-input")

    func next() async -> String? {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: readLine())
            }
        }
    }
}

@MainActor
struct DesktopIPCOutput {
    private let encoder = JSONEncoder()

    @discardableResult
    func write(_ event: DesktopEvent) -> Bool {
        do {
            var line = try encoder.encode(event)
            line.append(10)
            FileHandle.standardOutput.write(line)
            return true
        } catch {
            if var line = try? encoder.encode(
                DesktopEvent.error(CoreLocalization.string("Die Audio-Engine konnte den Zustand nicht übertragen.")))
            {
                line.append(10)
                FileHandle.standardOutput.write(line)
            }
            return false
        }
    }
}
