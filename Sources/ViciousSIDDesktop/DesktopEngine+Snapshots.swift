import Foundation
import ViciousSIDPlayerCore

extension DesktopEngine {
    func librarySnapshot() -> DesktopLibraryState {
        let parsed = LibrarySearchQuery(query)
        let visibleIndices = LibrarySearchSelection.indices(
            in: playlist, query: parsed, records: metadata.records, favoritesOnly: favoritesOnly,
            favorites: favorites,
            duration: { value in
                lengths.knownDuration(
                    md5: value.md5, subtune: 0, databaseLengths: database?.lengths(forMD5: value.md5),
                    clockMode: audio.clockMode,
                    personalDuration: playback.document.endTime(md5: value.md5, subtune: 0),
                    embeddedLengths: value.embeddedSongLengths)
            },
            heard: { history.hasHeard(md5: $0.md5) })
        visibleTrackIDs = visibleIndices.map { playlist.tracks[$0].id }
        func row(_ index: Int, depth: Int = 0) -> DesktopLibraryState.Row {
            let track = playlist.tracks[index]
            let details = metadata.records[track.id]?.metadata
            return .track(
                id: track.id, name: track.name, title: details?.title ?? track.name,
                folder: track.folderPath, index: index, depth: depth,
                favorite: favorites.contains(track.id),
                detail: track.name + " · " + (details?.author ?? CoreLocalization.string("Autor unbekannt")))
        }

        let rows: [DesktopLibraryState.Row]
        if folders, parsed.isEmpty, !favoritesOnly {
            let lookup = Dictionary(
                playlist.tracks.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
            rows =
                LibraryOutline.rows(of: folderTree, expanded: expanded).compactMap { item in
                    switch item {
                    case .folder(let folder):
                        return .folder(
                            id: folder.path, name: folder.name, depth: folder.depth,
                            expanded: folder.isExpanded, count: folder.trackCount)
                    case .track(let track):
                        return lookup[track.relativePath].map { row($0, depth: track.depth) }
                    }
                } + playlist.externalIndices.map { row($0) }
        } else {
            rows = visibleIndices.map { row($0) }
        }
        return .init(
            rows: rows, folders: folders, count: playlist.count, visible: visibleIndices.count,
            queryError: parsed.error ?? "", revision: revision,
            tunes: PlaylistMenuWindow.indices(count: playlist.count, anchor: currentIndex).map { index in
                .init(index: index, name: playlist.tracks[index].name)
            },
            saved: saved.document, indexing: metadata.isIndexing,
            indexed: metadata.indexedCount, total: metadata.totalCount)
    }

    func publishSnapshot(includeVisuals: Bool) {
        let subtune = audio.subtune
        let elapsed = audio.elapsed
        let duration = resolution
        let title = audio.sid?.metadata.title ?? "—"
        let listeningChanges = publishedListening != listening.document ? listening.document : nil
        let historyChanges = publishedHistory != history.document ? history.document : nil
        let playbackChanges = publishedPlayback != playback.document ? playback.document : nil
        let exportItems = publishedExportItems != exporter.items ? exporter.items : nil
        let exportSelection = publishedExportSelection != exporter.selectedIDs ? exporter.selectedIDs : nil
        let collection = DesktopCollectionSnapshot(controller: collection, exportNotice: collectionExportNotice)
        let snapshot = DesktopState(
            emptyBufferCount: audio.emptyBufferCount,
            activeLibraryID: libraryID, state: audio.state, elapsed: elapsed, duration: duration.seconds,
            elapsedText: PlaytimeFormat.string(elapsed), durationText: PlaytimeFormat.string(duration.seconds),
            durationSource: duration.source.rawValue, title: title.isEmpty ? currentTrack?.name ?? "—" : title,
            composer: audio.sid?.metadata.author ?? "—", info: audio.sid?.metadata.info ?? "—",
            personalReference: reference, trackID: currentTrack?.id ?? "",
            filename: currentTrack?.name ?? CoreLocalization.string("— Auswählen —"),
            path: currentTrack?.url.path ?? "",
            subtune: subtune, subtunes: audio.sid?.subtuneAmount ?? 1, volume: audio.volume,
            model: audio.model ?? 0, clock: audio.clockMode.rawValue, clockLabel: audio.effectiveClock.label,
            mixMuted: audio.mix.channelMuted, chipMuted: audio.mix.chipMuted, solos: audio.mix.soloChannels.sorted(),
            effectiveMuted: audio.mix.effectiveMuted(activeChips: audio.chips), filter: audio.filterEnabled,
            seeking: audio.isSeeking, loopA: audio.loop.start, loopB: audio.loop.end,
            loopEnabled: audio.loop.isEnabled, loopPreparing: audio.isPreparingLoop,
            revision: revision, scanning: isScanning, indexing: metadata.isIndexing,
            indexed: metadata.indexedCount, total: metadata.totalCount,
            stil: stilFields(subtune: subtune),
            subtuneFavorite: currentTrack.map { listening.isSubtuneFavorite(trackID: $0.id, subtune: subtune) }
                ?? false,
            remainingSleep: playback.remainingSleepSeconds,
            remainingSleepText: PlaytimeFormat.string(playback.remainingSleepSeconds),
            sleepActive: playback.hasSleepTimer, stopAfter: playback.stopAfterSubtune, expired: playback.didExpire,
            error: errorMessage ?? favoritesStore.storageError ?? listening.storageError ?? history.storageError
                ?? playback.storageError ?? saved.error ?? "",
            export: .init(
                state: String(describing: exporter.state), error: exporter.error ?? exporter.formatError ?? "",
                format: exporter.format.rawValue,
                formats: AudioExportFormat.allCases.filter(\.isAvailable).map(\.rawValue),
                canExport: exporter.canExport, isUsingSlice: exporter.isUsingSlice,
                progress: exporter.progress.map {
                    .init(
                        fraction: $0.fraction, fileName: $0.fileName, completed: $0.completedFiles, total: $0.totalFiles
                    )
                }),
            chips: includeVisuals ? audio.visualSnapshot() : nil,
            listening: listeningChanges, history: historyChanges, playback: playbackChanges,
            exportItems: exportItems?.map {
                .init(
                    id: $0.id, title: $0.title, duration: $0.durationDescription, channels: $0.channels,
                    activeChips: $0.activeChips, filename: $0.fileName)
            },
            exportSelected: exportSelection?.sorted(),
            collection: publishedCollection != collection ? collection.event : nil)
        // Die großen Dokumente gehen nur bei Änderungen über die Pipe.
        guard emit(.state(snapshot)) else { return }
        if let listeningChanges { publishedListening = listeningChanges }
        if let historyChanges { publishedHistory = historyChanges }
        if let playbackChanges { publishedPlayback = playbackChanges }
        if let exportItems { publishedExportItems = exportItems }
        if let exportSelection { publishedExportSelection = exportSelection }
        publishedCollection = collection
    }

    private func stilFields(subtune: Int) -> [DesktopState.Field] {
        guard let track = currentTrack else { return [] }
        return stil?.info(
            forFileURL: track.url, hvscRoot: stilRoot, relativePath: track.id, subtune: subtune
        )?.orderedFields.map { .init(label: $0.label, value: $0.value) } ?? []
    }
}
