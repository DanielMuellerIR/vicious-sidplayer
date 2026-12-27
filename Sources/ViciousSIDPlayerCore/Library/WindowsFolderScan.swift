#if os(Windows)
    import Foundation
    import WinSDK

    // Foundation rundet Windows-Dateizeiten beim Umrechnen anders.
    // Scan und anschließende Prüfung brauchen dieselbe Genauigkeit.
    private func windowsDate(_ time: FILETIME) -> Date {
        let ticks = UInt64(time.dwHighDateTime) << 32 | UInt64(time.dwLowDateTime)
        let seconds = Double(Int64(clamping: ticks) - 116444736000000000) / 10_000_000
        return Date(timeIntervalSince1970: seconds)
    }

    extension MusicLibraryEntry {
        func matchesWindowsFile(_ url: URL) throws -> Bool {
            var info = WIN32_FILE_ATTRIBUTE_DATA()
            let success = AtomicFileInstall.nativePath(url).withCString(encodedAs: UTF16.self) {
                GetFileAttributesExW($0, GetFileExInfoStandard, &info)
            }
            guard success else { throw NSError(domain: "Win32", code: Int(GetLastError())) }
            let size = Int(info.nFileSizeHigh) << 32 | Int(info.nFileSizeLow)
            return size == fileSize && windowsDate(info.ftLastWriteTime) == modificationDate
        }
    }

    extension MusicLibrary {
        /// FindFirstFile liefert Größe, Zeit und Attribute in einem Durchgang.
        /// Foundation fragt diese Werte sonst pro Eintrag mehrfach ab und kann
        /// bei skipDescendants auch benachbarte Ordner auslassen.
        static func scanWindows(_ root: URL, excluded: Set<String>) throws -> FolderScanResult {
            var pending = [""]
            var entries = [MusicLibraryEntry]()
            var failure: (path: String, message: String)?
            let base = AtomicFileInstall.nativePath(root)
            let prefix = base.hasSuffix("\\") ? base : base + "\\"
            let suffix = "." + SidFileType.fileExtension
            while let folder = pending.popLast() {
                try Task.checkCancellation()
                let path = prefix + folder.replacingOccurrences(of: "/", with: "\\")
                func recordError(_ code: DWORD) {
                    guard failure == nil else { return }
                    failure = (path, NSError(domain: "Win32", code: Int(code)).localizedDescription)
                }
                var item = WIN32_FIND_DATAW()
                let handle = (path + "*").withCString(encodedAs: UTF16.self) { FindFirstFileW($0, &item) }
                guard handle != INVALID_HANDLE_VALUE else {
                    let code = GetLastError()
                    if code != ERROR_FILE_NOT_FOUND && !(folder.isEmpty && code == ERROR_PATH_NOT_FOUND) {
                        recordError(code)
                    }
                    continue
                }
                defer { FindClose(handle) }
                repeat {
                    try Task.checkCancellation()
                    // Keine Junctions verfolgen. Sie können aus der Bibliothek
                    // heraus oder zyklisch in einen Vorfahren führen.
                    let flags = item.dwFileAttributes
                    guard flags & DWORD(FILE_ATTRIBUTE_HIDDEN) == 0 else { continue }
                    // IsReparseTagNameSurrogate: Cloud-Platzhalter sind keine Pfadumleitungen.
                    if flags & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0 && item.dwReserved0 & 0x2000_0000 != 0 {
                        continue
                    }
                    let name = withUnsafeBytes(of: &item.cFileName) {
                        String(decoding: $0.bindMemory(to: UInt16.self).prefix { $0 != 0 }, as: UTF16.self)
                    }
                    guard !name.hasPrefix("."), !folder.isEmpty || !excluded.contains(name) else { continue }
                    if flags & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0 {
                        pending.append(folder + name + "/")
                    } else if name.lowercased().hasSuffix(suffix) {
                        entries.append(
                            MusicLibraryEntry(
                                relativePath: folder + name, displayName: String(name.dropLast(suffix.count)),
                                fileSize: Int(item.nFileSizeHigh) << 32 | Int(item.nFileSizeLow),
                                modificationDate: windowsDate(item.ftLastWriteTime)))
                    }
                } while FindNextFileW(handle, &item)
                let code = GetLastError()
                if code != ERROR_NO_MORE_FILES { recordError(code) }
            }
            try Task.checkCancellation()
            entries.sort { $0.relativePath < $1.relativePath }
            // NTFS unterscheidet etwa NFC und NFD, die Swift als dieselbe ID behandelt.
            // Ein partieller Scan darf den letzten vollständigen Index nicht ersetzen.
            var previous: String?
            entries.removeAll { entry in
                defer { previous = entry.relativePath }
                guard entry.relativePath == previous else { return false }
                if failure == nil {
                    failure = (
                        entry.relativePath,
                        entry.relativePath + ": " + CocoaError(.fileWriteFileExists).localizedDescription
                    )
                }
                return true
            }
            return FolderScanResult(entries: entries, traversalError: failure)
        }
    }
#endif
