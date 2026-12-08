import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

enum AtomicFileInstall {
    /// Rename ersetzt ein bewusst gewähltes Ziel atomar. Batch verwendet
    /// dagegen einen Hardlink auf die fertige eigene Nachbardatei: Existiert
    /// das Ziel inzwischen, scheitert link mit EEXIST und erhält seine Bytes.
    /// Foundation replaceItemAt ist unter Linux dafür nicht zuverlässig.
    static func publish(_ source: URL, at destination: URL, replacingExisting: Bool) throws {
        let errorCode: Int32 = source.withUnsafeFileSystemRepresentation { sourcePath in
            destination.withUnsafeFileSystemRepresentation { destinationPath in
                guard let sourcePath, let destinationPath else { return EINVAL }
                let result = replacingExisting ? rename(sourcePath, destinationPath) : link(sourcePath, destinationPath)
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
    }
}
