import Foundation
import ViciousSIDPlayerCore

// Lokale, vererbte stdin/stdout-Pipe: kein Listener, kein HTTP-Dienst und keine
// von Webseiten erreichbare Dateischnittstelle. Jede Zeile ist ein JSON-Objekt.
public enum DesktopMain {
    @MainActor public static func run() async {
        let args = CommandLine.arguments
        func argument(_ key: String) -> String? {
            args.firstIndex(of: key).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }
        let output = DesktopIPCOutput()
        guard
            let support =
                argument("--support-dir").map({ URL(fileURLWithPath: $0, isDirectory: true) })
                ?? MusicLibraryLocation.support()
        else {
            output.write(
                .error(CoreLocalization.string("Der Ordner für die Desktop-Einstellungen ist nicht verfügbar.")))
            return
        }
        let engine = DesktopEngine(support: support, root: argument("--root"), output: output)
        await engine.start()
        let reader = DesktopIPCInput()
        let decoder = JSONDecoder()
        while let line = await reader.next() {
            do {
                let command = try decoder.decode(DesktopCommand.self, from: Data(line.utf8))
                if await engine.handle(command) { break }
            } catch {
                engine.emit(.error(error.localizedDescription))
            }
        }
        await engine.shutdown()
    }
}

@MainActor
final class DesktopEngine {
    let audio: DesktopAudio
    private let output: DesktopIPCOutput
    let support: URL
    let favoritesStore: PersonalCollectionFavoritesStore
    let listening: ListeningLibraryController
    let history: ListeningHistoryController
    let playback: PlaybackOptionsController
    let metadata = LibraryMetadataController()
    let saved: SavedLibrarySearchController
    let exporter = AudioExportController()
    let lengths: SongLengthResolver
    private(set) lazy var estimates = SongLengthEstimateController(resolver: lengths)
    private(set) lazy var collection = PersonalCollectionController(
        listening: listening, history: history, playback: playback, favorites: favoritesStore,
        supportURL: support,
        context: { [weak self] in
            guard let self, !isClosing else { throw PersonalCollectionImportError.unavailable }
            return .init(
                libraryID: libraryID, name: root.lastPathComponent,
                library: library ?? MusicLibrary(root: root, supportDirectory: support),
                openedFiles: playlist.tracks.filter(\.isExternal))
        },
        pause: { [weak self] in
            guard let self, !isClosing else { throw PersonalCollectionImportError.unavailable }
            return try pauseForCollection()
        },
        resume: { [weak self] in self?.resumeAfterCollection() },
        didApply: { [weak self] in
            guard let self else { return }
            favorites = PlaylistFavorites(ids: favoritesStore.read())
            revision += 1
        },
        auditMetadata: { [weak self] in
            guard let self else { return .init() }
            return .init(
                stil: stil, stilRoot: stilRoot, lengths: database, resolver: lengths,
                clockMode: audio.clockMode)
        })
    var root: URL
    var library: MusicLibrary?
    var playlist = Playlist()
    var currentIndex = -1
    var md5: String?
    var database: SonglengthDB?
    var stil: STILDatabase?
    var stilRoot: URL?
    var favorites = PlaylistFavorites()
    var settings: DesktopSettings = [:]
    var scanTask: Task<Void, Never>?
    var ticker: Task<Void, Never>?
    var scanGeneration = 0
    private var databaseLoadGeneration = 0
    var isScanning = false
    var revision = 0
    var playbackIntentRevision = 0
    var collectionPlaybackIntent: Int?
    var query = ""
    var favoritesOnly = false
    var folders = false
    var expanded: Set<String> = []
    var folderTree = MusicLibrary.folderTree(for: [])
    var visibleTrackIDs: [String] = []
    var visibleTracks: [PlaylistTrack] {
        let tracksByID = Dictionary(playlist.tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return visibleTrackIDs.compactMap { tracksByID[$0] }
    }
    var lastLibrarySignature = ""
    var lastSessionBucket = -1
    var errorMessage: String?
    var isClosing = false
    var suppressStartupAutoplay = false
    var initialRestoreComplete = false
    var settingsWritable = true
    var pendingRemoteTrack: (id: String, libraryID: String, intent: Int)?
    var publishedListening: ListeningLibraryDocument?
    var publishedHistory: ListeningHistoryDocument?
    var publishedPlayback: PlaybackSettingsDocument?
    var publishedExportItems: [AudioExportItem]?
    var publishedExportSelection: Set<Int>?
    var publishedCollection: DesktopCollectionSnapshot?
    var collectionExportNotice: String?
    var lastLibraryPublication = 0.0
    var lastLibraryRevision = -1
    var shuffle: Bool { settings["shuffle"]?.bool ?? false }
    var autoNext: Bool { settings["autoNext"]?.bool ?? true }
    var currentTrack: PlaylistTrack? { playlist.track(at: currentIndex) }
    var reference: ListeningPersonalReference? {
        guard let track = currentTrack, let md5 else { return nil }
        return .init(libraryID: libraryID, trackID: track.id, md5: md5, subtune: audio.subtune)
    }
    var libraryID: String { MusicLibrary.indexFileName(forRoot: root) }
    var resolution: SongLengthSelection.Resolution {
        lengths.durationResolution(
            md5: md5 ?? "", subtune: audio.subtune,
            databaseLengths: md5.flatMap { database?.lengths(forMD5: $0) },
            clockMode: audio.clockMode,
            personalDuration: playback.document.endTime(md5: md5, subtune: audio.subtune),
            embeddedLengths: audio.sid?.embeddedSongLengths)
    }

    init(
        support: URL, root: String?, audio: DesktopAudio = DesktopAudio(),
        output: DesktopIPCOutput = DesktopIPCOutput()
    ) {
        self.output = output
        self.audio = audio
        self.support = support
        lengths = SongLengthResolver(
            cache: SongLengthCache(fileURL: support.appendingPathComponent("song-length-cache.json")))
        favoritesStore = PersonalCollectionFavoritesStore(
            fileURL: support.appendingPathComponent("favorites.json"))
        let startup = PersonalCollectionStartup(supportURL: support, favorites: favoritesStore)
        listening = ListeningLibraryController(
            fileURL: support.appendingPathComponent(ListeningLibraryStore.fileName), startup: startup)
        history = ListeningHistoryController(
            fileURL: support.appendingPathComponent(ListeningHistoryStore.fileName), startup: startup)
        playback = PlaybackOptionsController(
            fileURL: support.appendingPathComponent(PlaybackSettingsStore.fileName), startup: startup)
        saved = SavedLibrarySearchController(
            fileURL: support.appendingPathComponent("saved-searches.json"))
        let settingsURL = support.appendingPathComponent("desktop-settings.json")
        if FileManager.default.fileExists(atPath: settingsURL.path) {
            do {
                let data = try Data(contentsOf: settingsURL)
                let value = try JSONDecoder().decode(DesktopSettings.self, from: data)
                guard (value["version"]?.int ?? 1) == 1 else { throw CocoaError(.fileReadCorruptFile) }
                settings = value
            } catch {
                settingsWritable = false
                errorMessage =
                    CoreLocalization.string(
                        "Die Desktop-Einstellungen sind nicht lesbar. Die vorhandene Datei bleibt erhalten.")
            }
        }
        self.root = URL(
            fileURLWithPath: root ?? settings["root"]?.string
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                    AutoplayFolder.defaultRelativePath
                ).path,
            isDirectory: true)
        favorites = PlaylistFavorites(storedValues: favoritesStore.read().sorted(), root: self.root)
        folders = settings["folders"]?.bool ?? false
        expanded = Set(settings["expanded"]?.strings ?? [])
        settings.removeValue(forKey: "volume")
        settings.removeValue(forKey: "autoNext")
    }
    func start() async {
        audio.onFailure = { [weak self] message in
            self?.errorMessage = message
            self?.emit(.error(message))
        }
        await listening.ready()
        await history.ready()
        await playback.ready()
        playback.onStopRequested = { [weak self] in
            self?.observe(force: true, playing: false)
            self?.audio.stop()
        }
        rescan()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self, !self.isClosing else { return }
                await self.tick()
            }
        }
        emit(.ready(settings: settings, root: root.path, profileReadable: settingsWritable))
    }
    @discardableResult
    func emit(_ event: DesktopEvent) -> Bool {
        output.write(event)
    }
    func pauseForCollection() throws -> Bool {
        guard audio.state == "Playing" else { return false }
        collectionPlaybackIntent = nil
        try audio.pause()
        collectionPlaybackIntent = playbackIntentRevision
        return true
    }
    func resumeAfterCollection() {
        guard collectionPlaybackIntent == playbackIntentRevision else { return }
        collectionPlaybackIntent = nil
        do { try audio.play() } catch { report(error) }
    }
    func saveSettings() throws {
        guard settingsWritable else { throw CocoaError(.fileWriteNoPermission) }
        settings["version"] = .integer(1)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        settings["root"] = .text(root.path)
        settings["folders"] = .boolean(folders)
        settings["expanded"] = .array(expanded.sorted().map(DesktopSetting.text))
        var persisted = settings
        persisted.removeValue(forKey: "autoNext")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try encoder.encode(persisted).write(
            to: support.appendingPathComponent("desktop-settings.json"), options: .atomic)
    }
    func observe(force: Bool = false, playing: Bool? = nil) {
        history.observe(
            reference: reference, title: audio.sid?.metadata.title ?? currentTrack?.name ?? "",
            position: audio.elapsed,
            knownDuration: resolution.source == .fallback ? nil : resolution.seconds,
            isPlaying: playing ?? (audio.state == "Playing"), force: force)
    }
    func tick() async {
        playback.refreshSleepTimer()
        guard !audio.isSeeking else { return }
        observe()
        let duration = resolution
        let previousLoop = audio.loop
        audio.loop.constrain(to: duration.seconds)
        if audio.loop != previousLoop { refreshLoop() }
        let envelope = playback.fadeEnvelope(
            duration: duration.seconds, elapsed: audio.elapsed, autoNext: autoNext,
            hasPersonalEnd: duration.source == .personal)
        audio.processor?.setFadeEnvelope(
            audio.loop.isEnabled
                ? PlaybackFadeEnvelope(timerEnd: envelope.timerEnd, seconds: envelope.seconds) : envelope)
        if let action = PlaybackCompletionPolicy.action(
            isPlaying: audio.state == "Playing", elapsed: audio.elapsed, duration: duration.seconds,
            currentSubtune: audio.subtune, subtuneCount: audio.sid?.subtuneAmount ?? 0,
            entry: listening.queue?.current, autoNext: autoNext,
            repeatMode: playback.document.repeatMode, hasExplicitEnd: duration.source == .personal,
            stopAfterSubtune: playback.stopAfterSubtune, loopEnabled: audio.loop.isEnabled)
        {
            do {
                switch action {
                case .stop:
                    observe(force: true, playing: false)
                    audio.stop()
                    playback.finishSubtuneStop()
                case .subtune(let sub):
                    try setSubtune(sub)
                    try audio.play()
                case .advanceEntry(let repeats): try next(previous: false, allowCycle: repeats)
                }
            } catch { report(error) }
        }
        let bucket = PlaybackSessionPosition.bucket(for: audio.elapsed)
        if bucket != lastSessionBucket {
            lastSessionBucket = bucket
            persistSession()
        }
    }
    func persistSession() {
        guard !shuffle, initialRestoreComplete else { return }
        settings["lastTrack"] = currentTrack.map { .text($0.id) }
        settings["lastSubtune"] = .integer(audio.subtune)
        settings["lastPosition"] = .number(audio.elapsed)
        do { try saveSettings() } catch { report(error) }
    }
    func refreshLoop() {
        Task {
            do { try await audio.installLoop() } catch is CancellationError {} catch { report(error) }
        }
    }
    func report(_ error: Error) {
        errorMessage = error.localizedDescription
        emit(.error(error.localizedDescription))
    }
    func rescan() {
        let initial = !initialRestoreComplete
        scanGeneration += 1
        let generation = scanGeneration
        let previousScan = scanTask
        previousScan?.cancel()
        metadata.cancel(clear: true)
        estimates.cancel()
        let root = root
        let support = support
        let restoredID = settings["lastTrack"]?.string
        let restoredSubtune = settings["lastSubtune"]?.int ?? 0
        let restoredPosition = settings["lastPosition"]?.double ?? 0
        isScanning = true
        scanTask = Task { [weak self] in
            // Auch der letzte Schreibschritt eines abgebrochenen Scans muss vor
            // einem neuen Leser oder Schreiber derselben Indexdatei enden.
            await previousScan?.value
            guard let self, isCurrentScan(generation) else { return }
            defer {
                if generation == scanGeneration { scanTask = nil }
            }
            async let loaded = MusicLibrary(
                root: root, supportDirectory: support,
                indexFileName: MusicLibrary.indexFileName(forRoot: root))
            let library = await loaded
            guard isCurrentScan(generation), await acceptLibrary(library, generation: generation) else { return }
            if initial, pendingRemoteTrack == nil, !playlist.isEmpty, currentIndex < 0 {
                await startInitialTrack(
                    id: restoredID, subtune: restoredSubtune, position: restoredPosition, scanGeneration: generation)
            }
            guard isCurrentScan(generation) else { return }
            do {
                async let changes = library.refresh()
                _ = try await changes
                guard isCurrentScan(generation), await acceptLibrary(library, generation: generation) else { return }
            } catch {
                guard isCurrentScan(generation) else { return }
                report(error)
            }
            isScanning = false
            revision += 1
            await loadDatabases()
            guard isCurrentScan(generation) else { return }
            if let pending = pendingRemoteTrack {
                pendingRemoteTrack = nil
                if pending.libraryID == libraryID, pending.intent == playbackIntentRevision,
                    let index = playlist.index(forID: pending.id)
                {
                    do { try load(index, autoplay: true) } catch { report(error) }
                }
            }
            if initial, currentIndex < 0, !playlist.isEmpty {
                await startInitialTrack(
                    id: restoredID, subtune: restoredSubtune, position: restoredPosition, scanGeneration: generation)
            }
            if initial, isCurrentScan(generation) { initialRestoreComplete = true }
        }
    }
    func isCurrentScan(_ generation: Int) -> Bool {
        generation == scanGeneration && !isClosing && !Task.isCancelled
    }
    func startInitialTrack(id: String?, subtune: Int, position: Double, scanGeneration: Int? = nil) async {
        do {
            if shuffle, var queue = listening.queue {
                // Neue Shuffle-Runde statt alter Session; explizite Listen-Subtunes bleiben erhalten.
                queue.restart(shuffled: true)
                listening.setQueue(queue)
            }
            if let entry = listening.queue?.current, let index = playlist.index(forID: entry.trackID) {
                try load(index, autoplay: false, updateQueue: false)
                try setSubtune(entry.subtune ?? (!shuffle && entry.trackID == id ? subtune : 0))
                if !shuffle, entry.trackID == id { try await audio.seek(position) }
            } else if !shuffle, let id, let index = playlist.index(forID: id) {
                try load(index, autoplay: false)
                try setSubtune(subtune)
                try await audio.seek(position)
            } else {
                try load(shuffle ? Int.random(in: 0..<playlist.count) : 0, autoplay: false)
            }
            if let scanGeneration, !isCurrentScan(scanGeneration) { return }
            initialRestoreComplete = true
            if !suppressStartupAutoplay { try audio.play() }
        } catch {
            if let scanGeneration, !isCurrentScan(scanGeneration) { return }
            report(error)
        }
    }
    private func acceptLibrary(_ library: MusicLibrary, generation: Int) async -> Bool {
        let entries = library.entries
        async let tree = MusicLibrary.folderTree(for: entries)
        let loadedTree = await tree
        guard isCurrentScan(generation) else { return false }
        self.library = library
        currentIndex = playlist.setLibrary(entries, root: root, keepingTrackAt: currentIndex)
        folderTree = loadedTree
        metadata.refresh(library: library)
        listening.activateLibrary(
            libraryID, tracks: playlist.tracks.map { ListeningEntry(trackID: $0.id) })
        revision += 1
        return true
    }
    func loadDatabases() async {
        databaseLoadGeneration += 1
        let request = databaseLoadGeneration
        let generation = scanGeneration
        let root = root
        let songPath = settings["songlengths"]?.string ?? ""
        let stilPath = settings["stil"]?.string ?? ""
        async let loaded = Self.readDatabases(root: root, songPath: songPath, stilPath: stilPath)
        let data = await loaded
        guard isCurrentScan(generation), request == databaseLoadGeneration else { return }
        database = data.0
        stil = data.1
        stilRoot = data.2
        planLength()
        revision += 1
    }
    private nonisolated static func readDatabases(
        root: URL, songPath: String, stilPath: String
    ) -> (SonglengthDB?, STILDatabase?, URL?) {
        let dbURL =
            songPath.isEmpty
            ? SonglengthDB.autodetect(nearFolder: root) : URL(fileURLWithPath: songPath)
        let stilURL =
            stilPath.isEmpty
            ? STILDatabase.autodetect(nearFolder: root) : URL(fileURLWithPath: stilPath)
        return (
            dbURL.flatMap { try? SonglengthDB.loadCancellable(url: $0) },
            stilURL.flatMap { try? STILDatabase.loadCancellable(url: $0) }, stilURL.map(STILDatabase.hvscRoot)
        )
    }
    func planLength() {
        estimates.resolve(
            md5: md5, subtune: audio.subtune,
            databaseLengths: md5.flatMap { database?.lengths(forMD5: $0) }, fileURL: currentTrack?.url,
            clockMode: audio.clockMode,
            personalDuration: playback.document.endTime(md5: md5, subtune: audio.subtune),
            embeddedLengths: audio.sid?.embeddedSongLengths,
            currentTrack: { [weak self] in (self?.md5, self?.audio.subtune ?? 0) },
            update: { [weak self] seconds in
                if seconds != nil { self?.revision += 1 }
            })
    }
    func load(_ index: Int, autoplay: Bool, updateQueue: Bool = true, expectedMD5: String? = nil) throws {
        playbackIntentRevision += 1
        guard let track = playlist.track(at: index) else { return }
        let prepared = try PlaybackTrack.load(from: track.url)
        if let expectedMD5, prepared.md5 != expectedMD5 { throw CocoaError(.fileReadCorruptFile) }
        observe(force: true, playing: false)
        audio.load(prepared.sid)
        currentIndex = index
        md5 = prepared.md5
        if updateQueue { makeDefaultQueue(at: index) }
        errorMessage = nil
        planLength()
        if autoplay {
            playback.acknowledgeManualPlayback()
            try audio.play()
        }
        revision += 1
    }
    func makeDefaultQueue(at index: Int) {
        listening.setQueue(
            ListeningQueue(
                libraryID: libraryID, name: CoreLocalization.string("Bibliothek"), kind: .library,
                entries: playlist.tracks.map { ListeningEntry(trackID: $0.id) }, startingAt: index,
                shuffled: shuffle, wraps: playlist.count > 1))
    }
    func setSubtune(_ sub: Int) throws {
        observe(force: true, playing: false)
        try audio.setSubtune(sub)
        if let track = currentTrack, var queue = listening.queue {
            queue.updateExplicitSubtune(sub, trackID: track.id)
            listening.setQueue(queue)
        }
        planLength()
        revision += 1
    }
    func playEntry(_ entry: ListeningEntry) throws {
        guard let index = playlist.index(forID: entry.trackID) else {
            throw CocoaError(.fileNoSuchFile)
        }
        try load(index, autoplay: false, updateQueue: false)
        try setSubtune(entry.subtune ?? 0)
        try audio.play()
    }
    func play() throws {
        playback.acknowledgeManualPlayback()
        if listening.queue == nil, currentIndex >= 0 { makeDefaultQueue(at: currentIndex) }
        if currentTrack == nil, !playlist.isEmpty { try load(0, autoplay: false) }
        try audio.play()
    }
    func next(previous: Bool, allowCycle: Bool = true, requiresDifferentEntry: Bool = false) throws {
        if var queue = listening.queue {
            let currentID = queue.current?.id
            let entry =
                previous ? queue.previous(allowCycle: allowCycle) : queue.next(allowCycle: allowCycle)
            if requiresDifferentEntry {
                guard let entry, entry.id != currentID, playlist.index(forID: entry.trackID) != nil else { return }
            }
            listening.setQueue(queue)
            if let entry { try playEntry(entry) } else { audio.stop() }
        } else if !playlist.isEmpty {
            guard !requiresDifferentEntry || playlist.count > 1 else { return }
            let index =
                previous
                ? playlist.previousIndex(before: currentIndex)
                : playlist.nextIndex(after: currentIndex, shuffle: shuffle)
            try load(index, autoplay: true)
        }
    }
    func shutdown() async {
        isClosing = true
        ticker?.cancel()
        scanTask?.cancel()
        estimates.cancel()
        exporter.cancel()
        observe(force: true, playing: false)
        persistSession()
        audio.stop()
        listening.flush()
        saved.flush()
        _ = playback.flush()
        _ = await history.flush()
    }
}
