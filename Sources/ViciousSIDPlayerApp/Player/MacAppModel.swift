import AppKit
import Combine
import Foundation
import OSLog
import ViciousSIDPlayerCore

let loadLog = Logger(subsystem: "com.viben.ViciousSIDPlayer", category: "load")

@MainActor
final class MacAppModel: ObservableObject {
    let coordinator = ViciousCoordinator()
    let listening: ListeningLibraryController
    let metadataIndex = LibraryMetadataController()
    let savedSearches = SavedLibrarySearchController()
    let playbackOptions: PlaybackOptionsController
    let history: ListeningHistoryController
    let collectionStartup: PersonalCollectionStartup
    let defaults: UserDefaults
    let sessionStore: PlaybackSessionStore
    let libraryReader = MacLibraryReader()
    let clockNow: () -> ContinuousClock.Instant
    var nextAllowedTransition: ContinuousClock.Instant?

    @Published var didFinishCollectionStartup = false
    @Published var isImportApplying = false
    @Published var collectionTransfer: PersonalCollectionController?
    var shuffle = false
    var autoNext = true
    @Published var library: MusicLibrary?
    @Published var playlist = Playlist()
    @Published var currentTrackIdx = -1
    @Published var folderTree = MusicLibrary.folderTree(for: [])
    @Published var folderTreeReady = false
    @Published var expandedFolders: Set<String>
    @Published var isScanningLibrary = false
    @Published var favorites = PlaylistFavorites()
    @Published var errorMessage: String?
    @Published var computedLength: Double?
    @Published var currentTrackLengths: [Double]?
    @Published var currentEmbeddedLengths: [Double]?
    @Published var currentMD5: String?
    @Published var stilDB: STILDatabase?
    var stilRoot: URL?
    var volume: Float = 1
    @Published var songlengthDB: SonglengthDB?
    var autoplayFolderPath = ""
    var songlengthsPath = ""
    var stilPath = ""
    var didInitialize = false
    var mediaCommandsConfigured = false
    var pendingAutoplayFolderChange = false
    var pendingTrackCommandID: String?
    var pendingInitialRestore: Bool?
    var suppressInitialPlayback = false
    var lastSavedBucket = -1
    var lastNowPlayingSecond = -1
    var listeningLibraryEntries: [ListeningEntry] = []
    var collectionSubscription: AnyCancellable?
    var importMayResume = false
    var folderTreeTask: Task<Void, Never>?
    var libraryScanTask: Task<Void, Never>?
    var stilLoadTask: Task<Void, Never>?
    var songlengthLoadTask: Task<Void, Never>?
    let lengthResolver: SongLengthResolver
    lazy var lengthEstimation = SongLengthEstimateController(resolver: lengthResolver)
    let fallbackDuration = 360.0
    static let expandedFoldersKey = "sidebarExpandedFolders"

    init(
        defaults: UserDefaults = .standard,
        support: URL? = MusicLibraryLocation.support(),
        lengthResolver: SongLengthResolver = SongLengthResolver(),
        clockNow: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.defaults = defaults
        self.clockNow = clockNow
        self.lengthResolver = lengthResolver
        self.sessionStore = PlaybackSessionStore(
            defaults: defaults, trackKey: "lastTrackPath",
            subtuneKey: "lastSubtune", positionKey: "lastPosition")
        let favoritesStore = PersonalCollectionFavoritesStore(
            defaults: defaults, key: PlaylistFavorites.userDefaultsKey)
        let startup = PersonalCollectionStartup(supportURL: support, favorites: favoritesStore)
        collectionStartup = startup
        listening = ListeningLibraryController(
            fileURL: support?.appendingPathComponent(ListeningLibraryStore.fileName), startup: startup)
        history = ListeningHistoryController(
            fileURL: support?.appendingPathComponent(ListeningHistoryStore.fileName), startup: startup)
        playbackOptions = PlaybackOptionsController(
            fileURL: support?.appendingPathComponent(PlaybackSettingsStore.fileName), startup: startup)
        expandedFolders = Set(defaults.stringArray(forKey: Self.expandedFoldersKey) ?? [])
    }

    func initialize(autoplayPath: String, songlengthsPath: String, stilPath: String, shuffle: Bool) {
        guard !didInitialize else {
            drainPendingOpenURLs()
            drainPendingRemoteCommands()
            return
        }
        didInitialize = true
        self.autoplayFolderPath = autoplayPath
        self.songlengthsPath = songlengthsPath
        self.stilPath = stilPath
        self.shuffle = shuffle
        Task { [weak self] in
            guard let self else { return }
            do { try await collectionStartup.ready() } catch {
                errorMessage = error.localizedDescription
                return
            }
            didFinishCollectionStartup = true
            AppDelegate.prepareTermination = { [weak self] in
                guard let self else { return true }
                observeHistory(force: true, playing: false)
                let listeningSaved = listening.flush()
                savedSearches.flush()
                let optionsSaved = playbackOptions.flush()
                let saved = await history.flush()
                return listeningSaved && optionsSaved && (saved || !history.hasUnsavedChanges)
            }
            restoreFavorites()
            coordinator.setVolume(volume)
            setupMediaRemoteCommands()
            loadSonglengthDB()
            loadSTIL()
            loadLocalAudioFolder(restoreSession: true)
            drainPendingOpenURLs()
            drainPendingRemoteCommands()
        }
    }

    func restoreFavorites() {
        let favoriteIDs = defaults.stringArray(forKey: PlaylistFavorites.userDefaultsKey) ?? []
        favorites = PlaylistFavorites(storedValues: favoriteIDs, root: library?.root)
    }

    func setShuffle(_ value: Bool) {
        shuffle = value
        listening.setShuffle(value)
    }

    func setAutoplayFolder(_ path: String) {
        autoplayFolderPath = path
        guard didFinishCollectionStartup else { return }
        guard !isImportApplying else {
            pendingAutoplayFolderChange = true
            return
        }
        reloadAutoplayFolder()
    }

    func finishCollectionImport() {
        if pendingAutoplayFolderChange {
            pendingAutoplayFolderChange = false
            reloadAutoplayFolder()
        }
        drainPendingOpenURLs()
        drainPendingRemoteCommands()
    }

    func listeningBecameReady() {
        restoreFavorites()
        syncListeningLibrary()
        resumePendingInitialPlayback()
    }

    func playbackPositionChanged(_ elapsed: Double) {
        observeHistory()
        let bucket = PlaybackSessionPosition.bucket(for: elapsed)
        if bucket != lastSavedBucket {
            lastSavedBucket = bucket
            saveSessionState()
        }
        if let second = Int(exactly: elapsed.rounded(.towardZero)), second != lastNowPlayingSecond {
            lastNowPlayingSecond = second
            updateNowPlayingInfo()
        }
        if !isTransitioning { handleConfiguredPlaybackEnd(elapsed: elapsed) }
    }

    var isTransitioning: Bool {
        guard let nextAllowedTransition else { return false }
        return clockNow() < nextAllowedTransition
    }

    func saveSessionState() {
        guard let track = playlist.track(at: currentTrackIdx) else { return }
        sessionStore.save(
            PlaybackSessionPosition(
                trackID: track.id, subtune: coordinator.currentSubtune,
                seconds: coordinator.elapsedSeconds))
    }
}
