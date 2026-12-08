import Combine
import Foundation
import ViciousSIDPlayerCore

extension MacAppModel {
    func preparePersonalCollection() -> Bool {
        guard !isImportApplying else { return false }
        let store = PersonalCollectionFavoritesStore(defaults: defaults, key: PlaylistFavorites.userDefaultsKey)
        let transfer = PersonalCollectionController(
            listening: listening, history: history, playback: playbackOptions,
            favorites: store, supportURL: MusicLibraryLocation.support(),
            context: { [weak self] in
                guard let self else { throw PersonalCollectionImportError.unavailable }
                guard let library else { throw PersonalCollectionImportError.unavailable }
                return .init(
                    libraryID: listening.activeLibraryID, name: library.root.lastPathComponent,
                    library: library, openedFiles: playlist.externalIndices.map { playlist.tracks[$0] })
            },
            pause: { [weak self] in
                guard let self else { return false }
                let playing = coordinator.isPlaying
                importMayResume = playing
                observeHistory(force: true, playing: false)
                if playing { coordinator.pause() }
                return playing
            },
            resume: { [weak self] in
                guard let self else { return }
                guard importMayResume, coordinator.isPaused else { return }
                importMayResume = false
                applyPlaybackOptions()
                coordinator.play()
                observeHistory(force: true)
            },
            didApply: { [weak self] in
                guard let self else { return }
                favorites = PlaylistFavorites(ids: store.read())
                if let library {
                    let entries = library.entries
                    currentTrackIdx = playlist.setLibrary(entries, root: library.root, keepingTrackAt: currentTrackIdx)
                    listeningLibraryEntries = playlist.tracks.map { ListeningEntry(trackID: $0.id) }
                    metadataIndex.refresh(library: library)
                    rebuildFolderTree(from: entries)
                }
                resolveComputedLengthIfNeeded()
                applyPlaybackOptions()
                updateNowPlayingInfo()
            },
            auditMetadata: { [weak self] in
                guard let self else { return .init() }
                return .init(
                    stil: stilDB, stilRoot: stilRoot, lengths: songlengthDB, resolver: lengthResolver,
                    clockMode: coordinator.clockMode,
                    knownContents: metadataIndex.records.compactMapValues { $0.metadata?.md5 })
            })
        collectionTransfer = transfer
        collectionSubscription = transfer.$isApplying.sink { [weak self] in self?.isImportApplying = $0 }
        return true
    }

    func closePersonalCollection() {
        guard collectionTransfer?.requiresRestart != true else { return }
        collectionTransfer = nil
        collectionSubscription = nil
    }
}
