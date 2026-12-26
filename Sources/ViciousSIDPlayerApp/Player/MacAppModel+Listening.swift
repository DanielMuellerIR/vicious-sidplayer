import Foundation
import ViciousSIDPlayerCore

extension MacAppModel {
    var currentHistoryReference: ListeningPersonalReference? {
        guard let track = playlist.track(at: currentTrackIdx), let currentMD5 else { return nil }
        return ListeningPersonalReference(
            libraryID: listening.activeLibraryID, trackID: track.id,
            md5: currentMD5, subtune: coordinator.currentSubtune)
    }
    func observeHistory(force: Bool = false, playing: Bool? = nil) {
        let known = SongLengthSelection.knownDuration(
            databaseLengths: currentTrackLengths, subtune: coordinator.currentSubtune,
            computed: computedLength, personalDuration: personalDuration, embeddedLengths: currentEmbeddedLengths)
        history.observe(
            reference: currentHistoryReference, title: coordinator.trackName,
            position: coordinator.elapsedSeconds, knownDuration: known,
            isPlaying: (playing ?? coordinator.isPlaying) && !coordinator.isPreparingSeek, force: force)
    }
    func playHistoryReference(_ reference: ListeningPersonalReference, position: Double) {
        guard position <= ViciousProcessor.maximumSeekSeconds else {
            errorMessage = CoreLocalization.string(
                "Positionssprünge sind bis 20:00 min möglich. Die gespeicherte Marke bleibt erhalten.")
            return
        }
        var contents = metadataIndex.records.compactMapValues { $0.metadata?.md5 }
        if let currentHistoryReference { contents[currentHistoryReference.trackID] = currentHistoryReference.md5 }
        switch ListeningReferenceResolver.resolve(reference, libraryID: listening.activeLibraryID, contents: contents) {
        case .found(let id):
            guard let index = playlist.tracks.firstIndex(where: { $0.id == id }),
                let data = try? Data(contentsOf: playlist.tracks[index].url),
                SonglengthDB.md5Hex(of: data) == reference.md5
            else {
                errorMessage = CoreLocalization.string("Der Titel fehlt oder sein Inhalt wurde geändert.")
                return
            }
            playbackOptions.acknowledgeManualPlayback()
            guard loadTrack(index: index, autoplay: false, subtune: reference.subtune ?? 0) else { return }
            if position > 0 { seek(to: position) }
            startPlayback()
        case .missing:
            errorMessage = CoreLocalization.string(
                "Der Titel wurde in dieser Sammlung noch nicht gefunden. Den Bibliotheksabgleich abwarten.")
        case .ambiguous:
            errorMessage = CoreLocalization.string(
                "Mehrere Dateien haben denselben Inhalt. Den gewünschten Titel in der Bibliothek auswählen.")
        }
    }
    var listeningCollectionID: String {
        library.map { MusicLibrary.indexFileName(forRoot: $0.root) } ?? "opened-files"
    }

    func refreshListeningLibrary(removeMissing: Bool = false) {
        listeningLibraryEntries = ListeningSelection.entries(in: playlist, scope: .library, favorites: favorites)
        syncListeningLibrary(removeMissing: removeMissing)
    }

    func syncListeningLibrary(removeMissing: Bool = false) {
        listening.activateLibrary(listeningCollectionID, tracks: listeningLibraryEntries, removeMissing: removeMissing)
    }

    func makeDefaultListeningQueue(at index: Int) {
        if listeningLibraryEntries.count != playlist.count { refreshListeningLibrary() }
        listening.setQueue(
            ListeningQueue(
                libraryID: listeningCollectionID, name: ListeningQueue.defaultLibraryName, kind: .library,
                entries: listeningLibraryEntries, startingAt: index, shuffled: shuffle, wraps: playlist.count > 1))
    }

    func ensureListeningQueue() {
        if listening.queue == nil, playlist.track(at: currentTrackIdx) != nil {
            makeDefaultListeningQueue(at: currentTrackIdx)
        }
    }

    func knownLibraryDuration(_ metadata: LibraryMetadata) -> Double? {
        lengthResolver.knownDuration(
            md5: metadata.md5, subtune: 0,
            databaseLengths: songlengthDB?.lengths(forMD5: metadata.md5), clockMode: coordinator.clockMode,
            personalDuration: playbackOptions.document.endTime(md5: metadata.md5, subtune: 0),
            embeddedLengths: metadata.embeddedSongLengths)
    }

    func startListeningScope(_ scope: ListeningScope, name: String) -> Bool {
        let entries = LibrarySearchSelection.entries(
            in: playlist, scope: scope, favorites: favorites, records: metadataIndex.records,
            duration: knownLibraryDuration, heard: { history.hasHeard(md5: $0.md5) })
        let wholeLibrary = scope == .library
        let start = shuffle && !entries.isEmpty ? Int.random(in: entries.indices) : 0
        return startListeningQueue(
            ListeningQueue(
                libraryID: listeningCollectionID, name: name,
                kind: wholeLibrary ? .library : .selection, entries: entries, startingAt: start,
                shuffled: shuffle, wraps: wholeLibrary && entries.count > 1))
    }

    func startSavedListeningList(_ list: SavedListeningList, entryID: UUID?) -> Bool {
        guard list.libraryID == listeningCollectionID else {
            errorMessage = CoreLocalization.string("Diese Hörfolge gehört zu einer anderen Sammlung.")
            return false
        }
        let start =
            entryID.flatMap { id in list.entries.firstIndex { $0.id == id } }
            ?? (shuffle && !list.entries.isEmpty ? Int.random(in: list.entries.indices) : 0)
        return startListeningQueue(
            ListeningQueue(
                libraryID: listeningCollectionID, name: list.displayName, kind: .savedList,
                entries: list.entries, startingAt: start, shuffled: shuffle))
    }

    func startListeningQueue(_ proposed: ListeningQueue) -> Bool {
        guard !isImportApplying else { return false }
        playbackOptions.acknowledgeManualPlayback()
        guard !proposed.items.isEmpty else {
            errorMessage = CoreLocalization.string("Diese Auswahl enthält keine Titel.")
            return false
        }
        var queue = proposed
        var skipped = 0
        for _ in 0..<queue.items.count {
            if let entry = queue.current, loadListeningEntry(entry, autoplay: true) {
                listening.setQueue(queue)
                if skipped > 0 {
                    errorMessage = CoreLocalization.format("%@ nicht abspielbare Einträge übersprungen.", skipped)
                }
                return true
            }
            skipped += 1
            guard queue.next() != nil else { break }
        }
        errorMessage = CoreLocalization.string("Kein Eintrag dieser Hörfolge ist abspielbar.")
        return false
    }

    @discardableResult
    func loadListeningEntry(_ entry: ListeningEntry, autoplay: Bool) -> Bool {
        guard !isImportApplying else { return false }
        var index = playlist.index(forID: entry.trackID)
        if index == nil, let url = entry.url(relativeTo: library?.root, allowExternal: true),
            FileManager.default.fileExists(atPath: url.path)
        {
            index = playlist.append([url], root: library?.root).firstIndex
            refreshListeningLibrary()
        }
        guard let index else {
            errorMessage = CoreLocalization.format("Titel nicht erreichbar: %@", entry.title)
            return false
        }
        return loadTrack(
            index: index, autoplay: autoplay, subtune: entry.subtune ?? 0,
            updateListeningQueue: false, replacingTransition: true)
    }

    func advanceListeningQueue(forward: Bool, autoplay: Bool, repeatSequence: Bool = false) {
        guard !isImportApplying else { return }
        guard var queue = listening.queue else { return }
        var skipped = 0
        for _ in 0..<max(1, queue.items.count) {
            guard
                let entry = forward
                    ? queue.next(allowCycle: repeatSequence) : queue.previous(allowCycle: repeatSequence)
            else {
                listening.setQueue(queue)
                if forward { stopPlayback() } else { seek(to: 0) }
                if skipped > 0 { errorMessage = CoreLocalization.format("%@ Einträge sind nicht abspielbar.", skipped) }
                return
            }
            if loadListeningEntry(entry, autoplay: autoplay) {
                listening.setQueue(queue)
                if skipped > 0 {
                    errorMessage = CoreLocalization.format("%@ nicht abspielbare Einträge übersprungen.", skipped)
                }
                return
            }
            skipped += 1
        }
        observeHistory(force: true, playing: false)
        coordinator.stop()
        errorMessage = CoreLocalization.string("Kein weiterer Eintrag dieser Hörfolge ist abspielbar.")
    }

    func selectListeningQueueEntry(_ id: UUID) {
        guard !isImportApplying else { return }
        playbackOptions.acknowledgeManualPlayback()
        guard var queue = listening.queue, let entry = queue.items.first(where: { $0.id == id }) else { return }
        if loadListeningEntry(entry, autoplay: true) {
            queue.select(id)
            listening.setQueue(queue)
        }
    }

    func enqueueLibraryTrack(_ index: Int) -> Bool {
        guard !isImportApplying, let track = playlist.track(at: index) else { return false }
        ensureListeningQueue()
        if listening.queue == nil {
            let entries = ListeningSelection.entries(in: playlist, scope: .library, favorites: favorites)
            guard let start = entries.firstIndex(where: { $0.trackID == track.id }) else { return false }
            let queue = ListeningQueue(
                libraryID: listeningCollectionID, name: ListeningQueue.defaultLibraryName, kind: .library,
                entries: entries, startingAt: start, shuffled: shuffle, wraps: entries.count > 1)
            playbackOptions.acknowledgeManualPlayback()
            guard let entry = queue.current, loadListeningEntry(entry, autoplay: true) else { return false }
            listening.setQueue(queue)
            return listening.queue?.current?.id == entry.id
        }
        listening.enqueueNext(ListeningEntry(trackID: track.id))
        return true
    }

    func appendLibraryTrack(_ index: Int, listID: UUID) {
        guard let track = playlist.track(at: index) else { return }
        listening.append(ListeningEntry(trackID: track.id), to: listID)
    }

    func appendCurrentListeningSubtune(_ listID: UUID) {
        guard let track = playlist.track(at: currentTrackIdx) else { return }
        listening.append(ListeningEntry(trackID: track.id, subtune: coordinator.currentSubtune), to: listID)
    }

}
