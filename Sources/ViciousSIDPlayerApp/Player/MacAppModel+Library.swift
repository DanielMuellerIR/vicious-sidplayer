import Foundation
import OSLog
import ViciousSIDPlayerCore

extension MacAppModel {
    func reloadAutoplayFolder() {
        clearPlaylist()
        loadLocalAudioFolder()
        if songlengthsPath.isEmpty { loadSonglengthDB() }
        if stilPath.isEmpty { loadSTIL() }
    }
    // Von aussen hereingereichte Dateien und Ordner: Drag & Drop, der
    // Oeffnen-Dialog und "Oeffnen mit". Sie werden NICHT in die Bibliothek
    // kopiert — der Nutzer will sie nur hoeren. Liegen sie unterhalb des
    // Autoplay-Ordners, bekommen sie trotzdem dessen relative Titel-ID und sind
    // damit dieselben Titel wie die aus dem Ordner-Scan.
    func handleDroppedURLs(_ urls: [URL]) {
        guard didFinishCollectionStartup, !isImportApplying else { return }
        loadLog.info("handleDroppedURLs: \(urls.count, privacy: .public) Eingabe-URL(s)")
        self.errorMessage = nil

        let (sidFiles, unreadable) = collectSIDURLs(from: urls)
        guard !sidFiles.isEmpty else {
            loadLog.error("handleDroppedURLs: keine .sid Dateien in der Eingabe gefunden")
            // Den unlesbaren Ast konkret nennen: „Keine .sid Dateien gefunden"
            // waere hier die falsche Auskunft.
            if let blocked = unreadable.first {
                self.errorMessage = CoreLocalization.format("Keine .sid Dateien gefunden. Nicht lesbar: %@", blocked)
            } else {
                self.errorMessage = CoreLocalization.string("Keine .sid Dateien gefunden.")
            }
            return
        }
        // Der Pfad kann persönliche Ordnernamen enthalten. Der Hash erlaubt
        // es, Meldungen zur selben Stelle im Unified Log wiederzuerkennen.
        if let blocked = unreadable.first {
            loadLog.error("handleDroppedURLs: Ast nicht lesbar: \(blocked, privacy: .private(mask: .hash))")
        }
        loadLog.info("handleDroppedURLs: \(sidFiles.count, privacy: .public) .sid Datei(en) gefunden")

        // Duplikatpruefung und Aufnahme stehen im Core und sind dort getestet.
        playbackOptions.acknowledgeManualPlayback()
        let additions = playlist.append(sidFiles, root: library?.root)
        metadataIndex.refreshOpenedFiles(playlist.externalIndices.map { playlist.tracks[$0] })
        refreshListeningLibrary()
        // Auch bei einer bereits geladenen Datei springt die Auswahl dorthin:
        // wer sie erneut hereinzieht, will sie hoeren.
        if let index = additions.firstIndex {
            loadTrack(index: index, autoplay: true, replacingTransition: true)
        }

        // Den Teilscan erst nach der Titelauswahl melden, die den vorherigen
        // Fehlertext löscht. Ein Ladefehler hat Vorrang.
        if let blocked = unreadable.first, self.errorMessage == nil {
            self.errorMessage = CoreLocalization.format("Ein Ordner war nicht lesbar: %@", blocked)
        }
    }

    // Sammelt die .sid-Dateien aus einer gemischten Eingabe von Dateien und
    // Ordnern. Ordner werden rekursiv durchsucht — mit demselben Scan, den auch
    // die Bibliothek benutzt (`MusicLibrary.scanFolder`); vorher standen dafuer
    // zwei eigene Schleifen in dieser Datei.
    //
    // Sortiert wird natuerlich nach Dateiname ("Track2" vor "Track10"), damit
    // ein hereingezogener Ordner in derselben Ordnung erscheint wie die
    // Bibliothek.
    func collectSIDURLs(from urls: [URL]) -> (urls: [URL], unreadable: [String]) {
        let fm = FileManager.default
        var found: [URL] = []
        var unreadable: [String] = []

        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }

            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                // Teilergebnis UND Fehler getrennt: Ein einziger unlesbarer
                // Unterordner soll die bereits gefundenen Titel nicht verwerfen.
                let scan = try? MusicLibrary.scanFolderAllowingPartialResults(
                    url, fileManager: fm)
                if let scan {
                    found.append(contentsOf: scan.entries.map { $0.url(relativeTo: url) })
                    if let failure = scan.traversalError {
                        unreadable.append(failure.path)
                    }
                } else {
                    unreadable.append(url.path)
                }
            } else if SidFileType.matches(url) {
                found.append(url)
            }
        }

        return (
            found.sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }, unreadable
        )
    }

    /// Probiert beim Start alle Playlist-Eintraege zyklisch. So blockiert weder
    /// ein kaputter gespeicherter Track noch ein kaputter erster Ordner-Eintrag
    func rebuildFolderTree(from entries: [MusicLibraryEntry]) {
        folderTreeTask?.cancel()
        folderTreeTask = Task(priority: .utility) { [weak self, libraryReader] in
            let tree = await libraryReader.folderTree(entries: entries)
            guard let self, !Task.isCancelled else { return }
            folderTreeTask = nil
            folderTree = tree
            folderTreeReady = true
        }
    }

    /// Einen Ordner der Ordneransicht auf- oder zuklappen.
    func toggleFolder(_ path: String) {
        if expandedFolders.contains(path) {
            expandedFolders.remove(path)
        } else {
            expandedFolders.insert(path)
        }
        saveExpandedFolders()
    }

    /// Alle Ordner aufklappen — bei einer HVSC sind das tausende Zeilen, aber
    /// die Liste laedt sie ohnehin nur bei Bedarf.
    func expandAllFolders() {
        expandedFolders = LibraryOutline.allFolderPaths(of: folderTree)
        saveExpandedFolders()
    }

    func collapseAllFolders() {
        expandedFolders.removeAll()
        saveExpandedFolders()
    }

    func saveExpandedFolders() {
        defaults.set(expandedFolders.sorted(), forKey: Self.expandedFoldersKey)
    }

    func clearPlaylist() {
        listening.setQueue(nil)
        listeningLibraryEntries = []
        observeHistory(force: true, playing: false)
        coordinator.stop()
        cancelLengthEstimate()
        cancelLibraryScan()
        metadataIndex.cancel(clear: true)
        nextAllowedTransition = nil
        playlist.removeAll()
        syncListeningLibrary()
        folderTreeTask?.cancel()
        folderTreeTask = nil
        folderTree = MusicLibrary.folderTree(for: [])
        folderTreeReady = false
        collapseAllFolders()
        currentTrackIdx = -1
        errorMessage = nil
        // Songlaengen-Zustand des (nicht mehr vorhandenen) Tracks zuruecksetzen.
        currentMD5 = nil
        currentEmbeddedLengths = nil
        currentTrackLengths = nil
        computedLength = nil
    }

    // Start-Playlist aus dem Autoplay-Ordner aufbauen.
    //
    // Der Ordner ist in den Einstellungen (Cmd+,) konfigurierbar; ohne eigene
    // Auswahl gilt ~/Music/Vicious SID Player/. Er liegt AUSSERHALB des Repos und
    // wird nie mit ausgeliefert. Die Aufloesung steht testbar in
    // `AutoplayFolder.resolve`, der Scan in `MusicLibrary` — beide im Core.
    ///
    /// - Parameter restoreSession: nur beim allerersten Laden `true`. Beim
    ///   Wechsel des Ordners in den Einstellungen waere ein Fortsetzen falsch —
    ///   der Nutzer hat gerade eine ANDERE Sammlung gewaehlt und erwartet, dass
    ///   sie vorn beginnt.
    func loadLocalAudioFolder(restoreSession: Bool = false) {
        suppressInitialPlayback = false
        let fm = FileManager.default
        guard let dir = AutoplayFolder.resolve(configuredPath: autoplayFolderPath, fm: fm) else { return }

        // Index und Caches gehoeren nicht in den Musikordner des Nutzers,
        // sondern nach "Application Support". Liefert das System den Ort nicht
        // (auf dem Mac praktisch ausgeschlossen), landet der Index im
        // temporaeren Verzeichnis: dann geht beim naechsten Start nur die
        // Abkuerzung verloren, gescannt wird ohnehin.
        let support = MusicLibraryLocation.support(fm: fm) ?? fm.temporaryDirectory
        let lib = MusicLibrary(
            root: dir,
            supportDirectory: support,
            fileManager: fm,
            indexFileName: MusicLibrary.indexFileName(forRoot: dir))
        library = lib
        migrateStoredIDs(root: lib.root)

        // Zuerst der beim letzten Start gespeicherte Index: Er steht sofort, die
        // Liste ist damit ohne Wartezeit da und die Wiedergabe kann beginnen.
        // Beim allerersten Start gibt es ihn noch nicht — dann bleibt die Liste
        // leer, bis der Scan unten fertig ist.
        let stored = lib.entries
        playlist.setLibrary(stored, root: lib.root)
        refreshListeningLibrary()
        rebuildFolderTree(from: stored)
        let startedFromStoredIndex = !playlist.isEmpty
        if startedFromStoredIndex {
            startInitialPlayback(restoreSession: restoreSession)
        }

        metadataIndex.refresh(library: lib)
        metadataIndex.refreshOpenedFiles(playlist.externalIndices.map { playlist.tracks[$0] })

        // Der Abgleich mit dem Dateisystem laeuft danach im Hintergrund und
        // zieht die Liste nach: neu hinzugekommene Dateien kommen dazu,
        // geloeschte verschwinden.
        refreshLibraryInBackground(
            lib,
            restoreSession: restoreSession,
            startPlaybackWhenDone: !startedFromStoredIndex)
    }

    /// Gleicht die Bibliothek abseits des Hauptthreads gegen das Dateisystem ab
    /// und zieht die Playlist danach nach.
    ///
    /// - Parameters:
    ///   - lib: die Bibliothek zur aktuellen Wurzel.
    ///   - restoreSession: ob die letzte Sitzung fortgesetzt werden soll (nur
    ///     beim allerersten Laden).
    ///   - startPlaybackWhenDone: `true`, wenn oben noch nichts gestartet werden
    ///     konnte, weil es keinen gespeicherten Index gab. Dann beginnt die
    ///     Wiedergabe mit dem Ergebnis dieses Scans.
    func refreshLibraryInBackground(
        _ lib: MusicLibrary,
        restoreSession: Bool,
        startPlaybackWhenDone: Bool
    ) {
        libraryScanTask?.cancel()
        isScanningLibrary = true
        libraryScanTask = Task(priority: .utility) { [weak self, libraryReader] in
            let entries = await libraryReader.refresh(lib)
            guard let self, !Task.isCancelled else { return }
            libraryScanTask = nil
            isScanningLibrary = false
            applyScannedLibrary(
                entries, root: lib.root, restoreSession: restoreSession, startPlayback: startPlaybackWhenDone)
        }
    }

    /// Traegt das Scan-Ergebnis in die Playlist ein.
    ///
    /// Der laufende Titel behaelt seine Position nicht: Die Liste wird neu
    /// sortiert. Ihn ueber seine stabile ID wiederzufinden, ist Sache des Cores
    /// (`Playlist.setLibrary(_:root:keepingTrackAt:)`) und dort getestet.
    @MainActor
    func applyScannedLibrary(
        _ entries: [MusicLibraryEntry],
        root: URL,
        restoreSession: Bool,
        startPlayback: Bool
    ) {
        currentTrackIdx = playlist.setLibrary(
            entries,
            root: root,
            keepingTrackAt: currentTrackIdx)
        refreshListeningLibrary(removeMissing: true)
        if let library { metadataIndex.refresh(library: library) }
        metadataIndex.refreshOpenedFiles(playlist.externalIndices.map { playlist.tracks[$0] })
        rebuildFolderTree(from: entries)
        loadLog.info("Bibliotheks-Abgleich fertig: \(entries.count, privacy: .public) Titel")
        // Ein waehrend des Scans eingegangener `track`-Befehl gewinnt gegen die
        // wiederhergestellte Sitzung und den normalen Starttitel: Der Nutzer
        // hat ihn gerade erst geschickt. Deshalb kommt er VOR dem Standardstart.
        var loadedPendingTrack = false
        if let id = pendingTrackCommandID {
            pendingTrackCommandID = nil
            switch RemoteCommand.resolveDeferredTrack(
                index: playlist.index(forID: id),
                startPlaybackWhenDone: startPlayback && !suppressInitialPlayback,
                isPlaying: coordinator.isPlaying)
            {
            case .select(let index, let autoplay):
                // Ein noch laufender Wechsel stammt vom Starttitel aus dem
                // gespeicherten Index. Der spaetere Fernsteuerbefehl darf diese
                // kurze Bedien-Sperre bewusst ueberstimmen.
                loadedPendingTrack = loadTrack(index: index, autoplay: autoplay, replacingTransition: true)
            case .unknown:
                loadLog.error(
                    "Fernsteuerung: Titel auch nach dem Scan nicht in der Liste (\(id, privacy: .private(mask: .hash)))"
                )
            }
        }
        // Nur wenn kein gepufferter Befehl erfolgreich war, nimmt der
        // Kaltstart wie bisher Sitzung oder ersten spielbaren Titel.
        if !playlist.isEmpty,
            PlaybackPolicy.shouldStartAfterScan(
                requested: startPlayback,
                suppressed: suppressInitialPlayback,
                currentTrackIndex: currentTrackIdx,
                pendingTrackLoaded: loadedPendingTrack)
        {
            startInitialPlayback(restoreSession: restoreSession)
        }
    }

    /// Bricht einen laufenden Bibliotheks-Abgleich ab und macht sein Ergebnis
    /// ungueltig. Noetig ueberall dort, wo die Liste bewusst geleert oder neu
    /// aufgebaut wird — sonst fuellte der spaeter fertig werdende Scan sie
    /// wieder auf, obwohl der Nutzer gerade auf den Papierkorb geklickt hat.
    func cancelLibraryScan() {
        libraryScanTask?.cancel()
        libraryScanTask = nil
        isScanningLibrary = false
        // Der zurueckgestellte Fernsteuerbefehl wartete auf genau dieses
        // Scan-Ergebnis. Ohne den Scan gibt es nichts mehr, worauf er warten
        // koennte — er darf nicht in einer spaeteren, anderen Liste zuschlagen.
        pendingTrackCommandID = nil
    }

    // Womit die App nach dem Aufbau der Start-Playlist beginnt.
    // Rechnet die gespeicherten absoluten Pfade auf relative Titel-IDs um,
    // sobald die Bibliothekswurzel feststeht.
    //
    // Ohne diesen Schritt waeren nach dem Umbau alle Favoriten wertlos: sie
    // stehen als absolute Pfade in den Einstellungen, die Titel heissen jetzt
    // relativ zum Autoplay-Ordner. Die Umrechnung ist mehrfach anwendbar, ein
    // spaeterer Start findet also nichts mehr zu tun.
    func migrateStoredIDs(root: URL) {
        let key = PlaylistFavorites.userDefaultsKey
        let stored = defaults.stringArray(forKey: key) ?? []
        let migrated = PlaylistFavorites(storedValues: stored, root: root)
        favorites = migrated
        if migrated.storageValue != stored.sorted() {
            defaults.set(migrated.storageValue, forKey: key)
            loadLog.info("Favoriten auf relative Pfade umgestellt: \(migrated.storageValue.count, privacy: .public)")
        }

        if let position = sessionStore.position {
            sessionStore.updateTrackID(PlaylistTrackID.migrate(position.trackID, root: root))
        }
    }

    // Favorit an/aus fuer einen Titel (persistent ueber seine stabile ID).
    func toggleFavorite(at index: Int) {
        guard let track = playlist.track(at: index) else { return }
        favorites.toggle(track.id)
        defaults.set(favorites.storageValue, forKey: PlaylistFavorites.userDefaultsKey)
    }

}
