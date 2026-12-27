import Foundation
import ViciousSIDPlayerCore

extension DesktopEngine {
    func handle(_ command: DesktopCommand) async -> Bool {
        if command.changesPlaybackIntent {
            playbackIntentRevision += 1
            pendingRemoteTrack = nil
        }
        if command.suppressesStartupAutoplay(isPlaying: audio.state == "Playing") {
            suppressStartupAutoplay = true
        }
        do {
            switch command {
            case .remote(let url):
                guard let url = URL(string: url), let command = RemoteCommand.parse(url) else {
                    return false
                }
                switch command {
                case .play: _ = await handle(.play)
                case .pause: _ = await handle(.pause)
                case .playPause: _ = await handle(.toggle)
                case .stop: _ = await handle(.stop)
                case .next: _ = await handle(.next)
                case .previous: _ = await handle(.previous)
                case .seek(let seconds): _ = await handle(.seek(seconds: seconds))
                case .subtune(let index): _ = await handle(.subtune(subtune: index))
                case .track(let id):
                    playbackIntentRevision += 1
                    pendingRemoteTrack = nil
                    if let index = playlist.index(forID: id) {
                        try load(index, autoplay: true)
                    } else if isScanning {
                        pendingRemoteTrack = (id, libraryID, playbackIntentRevision)
                    }
                }
            case .snapshot(let includeVisuals):
                publishSnapshot(includeVisuals: includeVisuals)
                // Der laufende Zähler steht bereits im kleinen Zustandsdelta.
                // Nur Änderungen der Inhalte rechtfertigen eine neue Titelliste.
                let signature =
                    "\(revision):\(metadata.revision):\(metadata.isIndexing):\(saved.isLoaded):\(history.document.heardMD5s.count)"
                let now = ProcessInfo.processInfo.systemUptime
                if signature != lastLibrarySignature
                    && (revision != lastLibraryRevision || now - lastLibraryPublication >= 0.5)
                {
                    lastLibrarySignature = signature
                    lastLibraryRevision = revision
                    lastLibraryPublication = now
                    emit(.library(librarySnapshot()))
                }
            case let .library(query, favoritesOnly):
                self.query = query
                self.favoritesOnly = favoritesOnly
                emit(.library(librarySnapshot()))
            case .open(let paths):
                let generation = scanGeneration
                var urls: [URL] = []
                for path in paths {
                    let url = URL(fileURLWithPath: path)
                    let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    if isDir {
                        async let scanned = try? MusicLibrary.scanFolder(url)
                        let entries = await scanned ?? []
                        guard isCurrentScan(generation) else { return false }
                        urls += entries.map { $0.url(relativeTo: url) }
                    } else if url.pathExtension.lowercased() == "sid" {
                        urls.append(url)
                    }
                }
                guard isCurrentScan(generation) else { return false }
                let additions = playlist.append(urls, root: root)
                metadata.refreshOpenedFiles(playlist.tracks.filter(\.isExternal))
                revision += 1
                if let index = additions.firstIndex { try load(index, autoplay: true) }
            case .select(let index): try load(index, autoplay: audio.state == "Playing")
            case .play:
                try play()
            case .pause:
                observe(force: true, playing: false)
                try audio.pause()
            case .toggle:
                if audio.state == "Playing" {
                    observe(force: true, playing: false)
                    try audio.pause()
                } else {
                    try play()
                }
            case .stop:
                observe(force: true, playing: false)
                audio.stop()
            case .next: try next(previous: false)
            case .previous: try next(previous: true)
            case .mediaNavigate(let previous): try next(previous: previous, requiresDifferentEntry: true)
            case .subtune(let subtune): try setSubtune(subtune)
            case .seek(let seconds):
                observe(force: true, playing: false)
                let position = min(resolution.seconds, max(0, seconds))
                Task {
                    do { try await audio.seek(position) } catch is CancellationError {} catch {
                        report(error)
                    }
                }
            case .volume(let volume):
                audio.volume = min(1, max(0, volume))
            case .model(let model):
                observe(force: true, playing: false)
                audio.model = [6581, 8580].contains(model) ? model : nil
                if audio.loop.isEnabled { refreshLoop() }
            case .clock(let mode):
                observe(force: true, playing: false)
                try await audio.changeClock(SidClockMode(rawValue: mode) ?? .auto)
                planLength()
                if audio.loop.isEnabled { refreshLoop() }
            case .mute(let channel):
                audio.mix.toggleChannelMuted(channel)
                if audio.loop.isEnabled { refreshLoop() }
            case .chipMute(let chip):
                audio.mix.toggleChipMuted(chip)
                if audio.loop.isEnabled { refreshLoop() }
            case .solo(let channel):
                audio.mix.toggleSolo(channel)
                if audio.loop.isEnabled { refreshLoop() }
            case .clearSolos:
                audio.mix.clearSolos()
                if audio.loop.isEnabled { refreshLoop() }
            case .filter:
                audio.filterEnabled.toggle()
                if audio.loop.isEnabled { refreshLoop() }
            case .loopA:
                audio.loop.setStart(audio.elapsed, duration: resolution.seconds)
                refreshLoop()
            case .loopB:
                audio.loop.setEnd(audio.elapsed, duration: resolution.seconds)
                refreshLoop()
            case .loopToggle:
                audio.loop.setEnabled(!audio.loop.isEnabled)
                refreshLoop()
            case .loopClear:
                audio.clearLoop()
            case .favorite(let id):
                var updated = favorites
                updated.toggle(id)
                try favoritesStore.persist(updated.ids)
                favorites = updated
                revision += 1
            case .subtuneFavorite:
                if let track = currentTrack {
                    listening.toggleSubtuneFavorite(trackID: track.id, subtune: audio.subtune)
                }
            case .folders:
                folders.toggle()
                try saveSettings()
                revision += 1
            case .expand(let id):
                if !expanded.insert(id).inserted { expanded.remove(id) }
                try saveSettings()
                revision += 1
            case .expandAll:
                expanded = LibraryOutline.allFolderPaths(of: folderTree)
                try saveSettings()
                revision += 1
            case .collapseAll:
                expanded = []
                try saveSettings()
                revision += 1
            case .clear:
                scanGeneration += 1
                scanTask?.cancel()
                metadata.cancel(clear: true)
                estimates.cancel()
                audio.unload()
                md5 = nil
                currentIndex = -1
                playlist.removeAll()
                visibleTrackIDs = []
                listening.setQueue(nil)
                isScanning = false
                initialRestoreComplete = true
                revision += 1
            case .settings(let settings):
                self.settings.merge(settings, uniquingKeysWith: { _, new in new })
                if let value = settings["root"]?.string, value != root.path {
                    pendingRemoteTrack = nil
                    initialRestoreComplete = true
                    audio.unload()
                    md5 = nil
                    currentIndex = -1
                    playlist.removeAll()
                    visibleTrackIDs = []
                    listening.setQueue(nil)
                    root = URL(fileURLWithPath: value, isDirectory: true)
                    rescan()
                }
                if settings["shuffle"] != nil { listening.setShuffle(shuffle) }
                try saveSettings()
                if settings["songlengths"] != nil || settings["stil"] != nil { await loadDatabases() }
            case .rescan: rescan()
            case .repeatMode(let mode): playback.setRepeatMode(PlaybackRepeatMode(rawValue: mode) ?? .off)
            case .fade(let seconds): playback.setFadeOutSeconds(seconds)
            case let .endTime(target, title, value):
                if let target = target.resolve(current: reference), !target.md5.isEmpty, let subtune = target.subtune {
                    try playback.setEndTime(
                        value,
                        target: .init(md5: target.md5, subtune: subtune, title: title))
                    planLength()
                    revision += 1
                }
            case .sleep(let minutes):
                playback.setSleepMinutes(minutes)
                try playback.startSleepTimer(seconds: Double(minutes) * 60)
            case .sleepCancel: playback.cancelSleepTimer()
            case .stopAfter: playback.stopAtSubtuneEnd()
            case .queueScope(let name):
                let scope: ListeningScope
                switch name {
                case "favorites": scope = .favorites
                case "folder": scope = .folder(currentTrack?.folderPath ?? "")
                default: scope = .library
                }
                let entries = ListeningSelection.entries(in: playlist, scope: scope, favorites: favorites)
                let queue = ListeningQueue(
                    libraryID: libraryID, name: name, entries: entries, shuffled: shuffle)
                listening.setQueue(queue)
                if let entry = queue.current { try playEntry(entry) }
            case .queueSelection:
                let entries = visibleTracks.map { ListeningEntry(trackID: $0.id) }
                let queue = ListeningQueue(
                    libraryID: libraryID, name: query.isEmpty ? CoreLocalization.string("Bibliothek") : query,
                    kind: .selection,
                    entries: entries, shuffled: shuffle)
                listening.setQueue(queue)
                if let entry = queue.current { try playEntry(entry) }
            case let .createList(name, trackID, empty):
                let entries: [ListeningEntry]
                if let id = trackID {
                    entries = [.init(trackID: id)]
                } else if empty {
                    entries = []
                } else {
                    entries = visibleTracks.map { ListeningEntry(trackID: $0.id) }
                }
                _ = listening.createList(name: name, entries: entries)
            case .saveQueue(let name):
                _ = listening.createList(name: name, entries: listening.queue?.items ?? [])
            case let .listMove(id, listID, offset):
                if let id, let listID {
                    listening.moveListEntry(id, in: listID, by: offset)
                }
            case let .listRemove(id, listID):
                if let id, let listID {
                    listening.removeListEntry(id, from: listID)
                }
            case let .listSubtune(id, listID, subtune):
                if let id, let listID {
                    listening.setSubtune(subtune, entryID: id, listID: listID)
                }
            case .enqueueNext(let trackID):
                if let id = trackID { listening.enqueueNext(.init(trackID: id)) }
            case let .appendTrack(id, trackID):
                if let id { listening.append(.init(trackID: trackID), to: id) }
            case let .renameList(id, name): if let id { listening.renameList(id, to: name) }
            case .deleteList(let id): if let id { listening.deleteList(id) }
            case .appendCurrent(let id):
                if let id, let track = currentTrack {
                    listening.append(.init(trackID: track.id, subtune: audio.subtune), to: id)
                }
            case let .playList(id, entryID):
                if let id, let list = listening.activeLists.first(where: { $0.id == id }) {
                    let start = entryID.flatMap { id in list.entries.firstIndex { $0.id == id } } ?? 0
                    let queue = ListeningQueue(list: list, startingAt: start, shuffled: shuffle)
                    listening.setQueue(queue)
                    if let entry = queue.current { try playEntry(entry) }
                }
            case .queuePlay(let id):
                if var queue = listening.queue, let id {
                    queue.select(id)
                    listening.setQueue(queue)
                    if let entry = queue.current { try playEntry(entry) }
                }
            case let .queueMove(id, offset): if let id { listening.moveQueueEntry(id, by: offset) }
            case .queueRemove(let id): if let id { listening.removeQueueEntry(id) }
            case .queueEnd:
                audio.stop()
                listening.setQueue(nil)
            case let .bookmark(target, name, position):
                if let target = target.resolve(current: reference) {
                    history.saveBookmark(
                        reference: target, title: name,
                        position: position ?? audio.elapsed)
                }
            case let .note(text, file):
                if let reference {
                    let target =
                        file
                        ? ListeningPersonalReference(
                            libraryID: reference.libraryID, trackID: reference.trackID, md5: reference.md5)
                        : reference
                    history.setNote(text, for: target)
                }
            case let .noteReference(reference, text):
                if let reference {
                    history.setNote(text, for: reference)
                }
            case .removeBookmark(let id): if let id { history.removeBookmark(id) }
            case .clearHistory: history.clearHistory()
            case let .playReference(reference, position):
                guard let reference else { throw CocoaError(.fileNoSuchFile) }
                var contents = metadata.records.compactMapValues { $0.metadata?.md5 }
                if reference.libraryID == libraryID, let index = playlist.index(forID: reference.trackID),
                    let data = try? Data(contentsOf: playlist.tracks[index].url)
                {
                    contents[reference.trackID] = SonglengthDB.md5Hex(of: data)
                }
                switch ListeningReferenceResolver.resolve(reference, libraryID: libraryID, contents: contents) {
                case .found(let id):
                    guard let index = playlist.index(forID: id) else { throw CocoaError(.fileNoSuchFile) }
                    try load(index, autoplay: false, expectedMD5: reference.md5)
                    try setSubtune(reference.subtune ?? 0)
                    let intent = playbackIntentRevision
                    try await audio.seek(position)
                    if intent == playbackIntentRevision { try audio.play() }
                case .missing:
                    throw CocoaError(.fileNoSuchFile)
                case .ambiguous:
                    errorMessage = CoreLocalization.string(
                        "Mehrere Dateien haben denselben Inhalt. Den Titel in der Bibliothek auswählen.")
                }
            case .saveSearch(let name):
                saved.save(name: name, query: query, favoritesOnly: favoritesOnly)
                revision += 1
            case let .renameSearch(id, name):
                if let id {
                    saved.rename(id, to: name)
                    revision += 1
                }
            case .deleteSearch(let id):
                if let id {
                    saved.remove(id)
                    revision += 1
                }
            case .exportPrepare(let scope):
                let sources: [AudioExportSource]
                if scope == "selection" {
                    sources = visibleTracks.map { .init(url: $0.url) }
                } else if let track = currentTrack {
                    sources = [
                        .init(url: track.url, subtune: scope == "file" ? nil : audio.subtune)
                    ]
                } else {
                    sources = []
                }
                exporter.prepare(
                    sources: sources,
                    durations: .init(
                        resolver: lengths, database: database, settings: playback.document,
                        clockMode: audio.clockMode))
            case .exportSelect(let id): exporter.toggleSelection(id)
            case .exportDuration(let value): exporter.setDuration(value)
            case .exportSlice: if let range = audio.loop.range { exporter.setSlice(range) }
            case .exportFormat(let value):
                guard let format = AudioExportFormat(rawValue: value), format.isAvailable else {
                    throw AudioExportError.encoderUnavailable(value)
                }
                await exporter.waitForPreparation()
                exporter.setFormat(format)
            case let .export(directory, mix, channel, quality):
                guard !directory.isEmpty, let bitrate = AACExportQuality(rawValue: quality) else {
                    throw AudioExportError.invalidDestination
                }
                let selection: AudioExportMix
                switch mix {
                case "full": selection = .full
                case "current": selection = .current(audio.mix)
                case "channel": selection = .channel(channel)
                default: throw AudioExportError.invalidDestination
                }
                await exporter.waitForPreparation()
                let directory = URL(fileURLWithPath: directory)
                exporter.renameForDirectory(directory)
                await exporter.waitForPreparation()
                guard exporter.error == nil else { throw CocoaError(.fileWriteFileExists) }
                exporter.export(
                    directory: directory,
                    options: .init(
                        modelOverride: audio.model, clockMode: audio.clockMode, mix: selection,
                        filterEnabled: audio.filterEnabled, fadeOutSeconds: playback.document.fadeOutSeconds,
                        format: exporter.format, aacQuality: bitrate))
            case .exportCancel: exporter.cancel()
            case .collectionReset:
                collection.reset()
                collectionExportNotice = nil
            case let .collectionArea(area, enabled):
                if let area = PersonalCollectionArea(rawValue: area) {
                    await collection.select(area, enabled: enabled)
                }
            case .collectionExport(let path):
                let destination = URL(fileURLWithPath: path)
                Task {
                    await collection.prepareExport()
                    if let data = collection.exportData {
                        do {
                            try data.write(to: destination, options: .atomic)
                            collectionExportNotice = CoreLocalization.string("Sammlungsdaten exportiert.")
                        } catch { report(error) }
                    }
                }
            case .collectionImport(let path):
                let source = URL(fileURLWithPath: path)
                collectionExportNotice = nil
                Task { await collection.readImport(from: source) }
            case let .collectionChoice(choice, id):
                if let choice = PersonalCollectionMergeChoice(rawValue: choice) {
                    await collection.choose(choice, for: id)
                }
            case .collectionSkipped(let enabled): collection.confirmedSkippedEntries = enabled
            case .collectionApply:
                Task {
                    await collection.apply()
                    revision += 1
                }
            case let .collectionAcceptPath(reference, enabled):
                if let reference {
                    await collection.acceptPath(reference, enabled: enabled)
                }
            case .audit: collection.startAudit()
            case .auditExport(let path):
                let destination = URL(fileURLWithPath: path)
                guard let audit = collection.auditReport, destination.pathExtension.lowercased() == "json" else {
                    throw CocoaError(.fileWriteInvalidFileName)
                }
                try await Task.detached {
                    try CollectionAudit.exportReport(audit).write(to: destination, options: .atomic)
                }.value
                collectionExportNotice = CoreLocalization.string("Sammlungsdaten exportiert.")
            case .auditCancel: collection.cancelAudit()
            case let .auditSelect(id, enabled):
                collection.selectAuditRepair(id, enabled: enabled)
            case .auditRepair:
                Task {
                    await collection.applyAuditRepairs()
                    revision += 1
                }
            case .quit: return true
            }
        } catch { report(error) }
        return false
    }
}
