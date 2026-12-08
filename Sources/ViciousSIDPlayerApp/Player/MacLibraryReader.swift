import Foundation
import OSLog
import ViciousSIDPlayerCore

struct MacLibraryReader: Sendable {
    func songlengths(configuredPath: String, autoplayPath: String) async -> SonglengthDB? {
        await read {
            guard
                let url = metadataURL(
                    configuredPath: configuredPath, autoplayPath: autoplayPath,
                    autodetect: { SonglengthDB.autodetect(nearFolder: $0) })
            else { return nil }
            return try? SonglengthDB.loadCancellable(url: url)
        }
    }

    func stil(configuredPath: String, autoplayPath: String) async -> (STILDatabase?, URL?) {
        await read {
            guard
                let url = metadataURL(
                    configuredPath: configuredPath, autoplayPath: autoplayPath,
                    autodetect: { STILDatabase.autodetect(nearFolder: $0) }),
                let database = try? STILDatabase.loadCancellable(url: url)
            else { return (nil, nil) }
            return (database, STILDatabase.hvscRoot(forSTILFile: url))
        }
    }

    func folderTree(entries: [MusicLibraryEntry]) async -> MusicLibraryFolder {
        await read { MusicLibrary.folderTree(for: entries) }
    }

    func refresh(_ library: MusicLibrary) async -> [MusicLibraryEntry] {
        await read {
            // Bei einem nicht erreichbaren Ordner bleibt der gespeicherte Index gültig.
            do {
                _ = try library.refresh()
            } catch is CancellationError {
                return library.entries
            } catch {
                loadLog.error("Bibliotheks-Scan fehlgeschlagen: \(error.localizedDescription, privacy: .private)")
            }
            return library.entries
        }
    }

    private func read<Value: Sendable>(_ operation: @escaping @Sendable () -> Value) async -> Value {
        // Ein langsamer Metadatenpfad darf den Cache und Ordnerbaum nicht verzögern.
        async let result = operation()
        return await result
    }

    private func metadataURL(
        configuredPath: String,
        autoplayPath: String,
        autodetect: (URL) -> URL?
    ) -> URL? {
        guard !Task.isCancelled else { return nil }
        if !configuredPath.isEmpty {
            return URL(fileURLWithPath: (configuredPath as NSString).expandingTildeInPath)
        }
        return AutoplayFolder.resolve(configuredPath: autoplayPath).flatMap(autodetect)
    }
}
