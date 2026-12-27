import Foundation
#if os(Windows)
    import WinSDK
#elseif canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

enum AtomicFileInstall {
    #if os(Windows)
        /// Die absolute UTF-16-Form mit Präfix schützt auch bei mehr als MAX_PATH Zeichen.
        static func nativePath(_ url: URL) -> String {
            var path = url.standardizedFileURL.path.replacingOccurrences(of: "/", with: "\\")
            if let host = url.host, !host.isEmpty, !path.hasPrefix("\\\\") {
                path = "\\\\" + host + path
            }
            if path.hasPrefix("\\\\?\\") { return path }
            if path.hasPrefix("\\\\") { return "\\\\?\\UNC\\" + path.dropFirst(2) }
            return "\\\\?\\" + path
        }
    #endif

    /// Rename ersetzt ein bewusst gewähltes Ziel atomar. Batch verwendet
    /// dagegen einen Hardlink auf die fertige eigene Nachbardatei: Existiert
    /// das Ziel inzwischen, scheitert link mit EEXIST und erhält seine Bytes.
    /// Foundation replaceItemAt ist unter Linux dafür nicht zuverlässig.
    static func publish(_ source: URL, at destination: URL, replacingExisting: Bool) throws {
        #if os(Windows)
            // Quelle und Ziel liegen im selben Ordner. Ohne REPLACE_EXISTING
            // gewinnt eine zwischenzeitlich angelegte Datei das Rennen.
            let flags = replacingExisting ? DWORD(MOVEFILE_REPLACE_EXISTING) : 0
            let success = nativePath(source).withCString(encodedAs: UTF16.self) { from in
                nativePath(destination).withCString(encodedAs: UTF16.self) { to in
                    MoveFileExW(from, to, flags)
                }
            }
            if !success {
                let code = GetLastError()
                let exists = code == DWORD(ERROR_FILE_EXISTS) || code == DWORD(ERROR_ALREADY_EXISTS)
                throw NSError(
                    domain: exists ? NSPOSIXErrorDomain : "Win32",
                    code: exists ? Int(EEXIST) : Int(code), userInfo: [NSURLErrorKey: destination])
            }
        #else
            let errorCode: Int32 = source.withUnsafeFileSystemRepresentation { sourcePath in
                destination.withUnsafeFileSystemRepresentation { destinationPath in
                    guard let sourcePath, let destinationPath else { return EINVAL }
                    let result =
                        replacingExisting ? rename(sourcePath, destinationPath) : link(sourcePath, destinationPath)
                    if result == 0 { return 0 }
                    return errno
                }
            }
            guard errorCode == 0 else {
                throw NSError(
                    domain: NSPOSIXErrorDomain,
                    code: Int(errorCode),
                    userInfo: [
                        NSFilePathErrorKey: destination.path,
                        NSURLErrorKey: destination,
                    ]
                )
            }
        #endif
    }
}
