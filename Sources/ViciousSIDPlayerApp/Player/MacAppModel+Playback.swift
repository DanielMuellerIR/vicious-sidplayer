import Foundation
import OSLog
import ViciousSIDPlayerCore

extension MacAppModel {
    func selectTrack(at index: Int, replacingTransition: Bool = false) {
        loadTrack(index: index, autoplay: coordinator.isPlaying, replacingTransition: replacingTransition)
    }
    // Play/Pause umschalten: pause() haelt an und behaelt die Position, play() setzt
    // dort fort (bzw. baut beim ersten Mal die Wiedergabe auf).
    func togglePlayPause() {
        guard !isImportApplying else {
            importMayResume = false
            return
        }
        if coordinator.isPlaying { pausePlayback() } else { startPlayback() }
    }

    func applyPlaybackOptions() {
        coordinator.setLoopDuration(currentDuration)
        coordinator.setFadeEnvelope(
            playbackOptions.fadeEnvelope(
                duration: currentDuration, elapsed: coordinator.elapsedSeconds,
                autoNext: autoNext, hasPersonalEnd: personalDuration != nil))
    }
    func resumePendingInitialPlayback() {
        guard playbackOptions.isLoaded, listening.isLoaded, let restore = pendingInitialRestore,
            !suppressInitialPlayback
        else { return }
        pendingInitialRestore = nil
        startInitialPlayback(restoreSession: restore)
    }
    func setPlaybackSubtune(_ sub: Int, updateQueue: Bool) {
        guard !isImportApplying else { return }
        observeHistory(force: true, playing: false)
        coordinator.setSubtune(sub: sub)
        if updateQueue, let track = playlist.track(at: currentTrackIdx), var queue = listening.queue {
            queue.updateExplicitSubtune(sub, trackID: track.id)
            listening.setQueue(queue)
        }
        resolveComputedLengthIfNeeded()
        applyPlaybackOptions()
        observeHistory(force: true)
    }

    func handleConfiguredPlaybackEnd(elapsed: Double) {
        guard
            let action = PlaybackCompletionPolicy.action(
                isPlaying: coordinator.isPlaying, elapsed: elapsed, duration: currentDuration,
                currentSubtune: coordinator.currentSubtune, subtuneCount: coordinator.subtunesCount,
                entry: listening.queue?.current,
                autoNext: autoNext, repeatMode: playbackOptions.document.repeatMode,
                hasExplicitEnd: personalDuration != nil || playbackOptions.document.fadeOutSeconds > 0,
                stopAfterSubtune: playbackOptions.stopAfterSubtune, loopEnabled: coordinator.playbackLoop.isEnabled)
        else { return }
        switch action {
        case .stop:
            if playbackOptions.stopAfterSubtune { playbackOptions.finishSubtuneStop() } else { stopPlayback() }
        case .subtune(let sub): setPlaybackSubtune(sub, updateQueue: false)
        case .advanceEntry(let repeatSequence):
            ensureListeningQueue()
            advanceListeningQueue(forward: true, autoplay: true, repeatSequence: repeatSequence)
        }
    }

    func startPlayback() {
        guard !isImportApplying, didFinishCollectionStartup else { return }
        guard playlist.track(at: currentTrackIdx) != nil else { return }
        suppressInitialPlayback = false
        playbackOptions.acknowledgeManualPlayback()
        ensureListeningQueue()
        applyPlaybackOptions()
        coordinator.play()
        observeHistory(force: true)
    }

    func pausePlayback() {
        if isImportApplying {
            importMayResume = false
            return
        }
        suppressInitialPlayback = true
        pendingTrackCommandID = nil
        observeHistory(force: true, playing: false)
        coordinator.pause()
    }

    func stopPlayback() {
        if isImportApplying { importMayResume = false }
        suppressInitialPlayback = true
        pendingTrackCommandID = nil
        observeHistory(force: true, playing: false)
        coordinator.stop()
    }

    // Relatives Vor-/Zurueckspringen, auf [0, Songdauer] begrenzt. Funktioniert auch
    // im pausierten/gestoppten Zustand (coordinator.seek puffert die Position dann).
    func skip(by delta: Double) {
        let target = min(currentDuration, max(0.0, coordinator.elapsedSeconds + delta))
        seek(to: target)
    }

    func seek(to seconds: Double) {
        guard !isImportApplying else { return }
        observeHistory(force: true, playing: false)
        coordinator.seek(seconds: seconds)
        playbackOptions.refreshSleepTimer()
        applyPlaybackOptions()
        updateNowPlayingInfo()
    }
    // Vorherigen / Nächsten Titel in der Playlist abspielen.
    func playPreviousTrack() {
        ensureListeningQueue()
        advanceListeningQueue(forward: false, autoplay: coordinator.isPlaying)
    }

    func playNextTrack() {
        ensureListeningQueue()
        advanceListeningQueue(forward: true, autoplay: coordinator.isPlaying)
    }

    @discardableResult
    func loadTrack(
        index: Int, autoplay: Bool, subtune: Int = 0,
        updateListeningQueue: Bool = true, replacingTransition: Bool = false
    ) -> Bool {
        guard !isImportApplying, didFinishCollectionStartup else { return false }
        guard replacingTransition || !isTransitioning else { return false }
        guard let track = playlist.track(at: index) else { return false }
        if replacingTransition { nextAllowedTransition = nil }

        errorMessage = nil
        do {
            let loaded = try PlaybackTrack.load(from: track.url, subtune: subtune)
            cancelLengthEstimate()
            observeHistory(force: true, playing: false)
            coordinator.stop()
            currentTrackIdx = index
            coordinator.setSid(loaded.sid, fallbackTitle: loaded.fallbackTitle)
            if subtune > 0 { coordinator.setSubtune(sub: subtune) }
            coordinator.setVolume(volume)
            pendingInitialRestore = nil
            if updateListeningQueue { makeDefaultListeningQueue(at: index) }
            currentMD5 = loaded.md5
            currentEmbeddedLengths = loaded.sid.embeddedSongLengths
            currentTrackLengths = songlengthDB?.lengths(forMD5: loaded.md5)
            resolveComputedLengthIfNeeded()
            applyPlaybackOptions()
            playbackOptions.refreshSleepTimer()
            if autoplay, !playbackOptions.didExpire {
                coordinator.play()
                observeHistory(force: true)
            }
            // Nur der zuletzt erfolgreich geladene Titel bestimmt die Frist.
            nextAllowedTransition = clockNow().advanced(by: .milliseconds(400))
            return true
        } catch PlaybackTrack.LoadError.invalidSubtune {
            errorMessage = CoreLocalization.format("Subtune %@ ist in %@ nicht vorhanden.", subtune + 1, track.name)
            return false
        } catch {
            loadLog.error(
                "loadTrack[\(index, privacy: .public)] Parser-Fehler: \(error.localizedDescription, privacy: .private)")
            errorMessage = CoreLocalization.format("Parser-Fehler: %@", error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func loadFirstPlayableTrack(startingAt index: Int, autoplay: Bool) -> Bool {
        guard !playlist.isEmpty else { return false }
        let start = max(0, min(index, playlist.count - 1))
        for offset in 0..<playlist.count {
            let candidate = (start + offset) % playlist.count
            if loadTrack(index: candidate, autoplay: autoplay) { return true }
        }
        return false
    }
    //
    // Ohne Shuffle wird die letzte Sitzung fortgesetzt (Titel, Subtune,
    // Position), sofern der Titel noch da ist. Mit Shuffle beginnt jeder Start
    // bewusst zufaellig — deshalb wird dann gar nicht wiederhergestellt.
    func startInitialPlayback(restoreSession: Bool) {
        guard listening.isLoaded && playbackOptions.isLoaded else {
            pendingInitialRestore = restoreSession
            return
        }
        syncListeningLibrary()
        let restored = restoreSession && !shuffle ? restoredSession() : nil
        if restoreSession, var queue = listening.queue, !queue.items.isEmpty {
            if shuffle { queue.restart(shuffled: true, preservePending: true) } else { queue.setShuffle(false) }
            if let entry = queue.current, loadListeningEntry(entry, autoplay: true) {
                listening.setQueue(queue)
                if let restored, entry.trackID == restored.trackID {
                    restorePlaybackPosition(
                        restored, restoreSubtune: entry.subtune == nil || playbackOptions.document.repeatMode == .file)
                }
                return
            }
            // Ein fehlender Eintrag darf die naechsten lesbaren Titel der
            // gespeicherten Folge nicht durch eine fremde Bibliotheksfolge ersetzen.
            listening.setQueue(queue)
            advanceListeningQueue(forward: true, autoplay: true)
            return
        }
        if let restored, let index = playlist.index(forID: restored.trackID) {
            if loadTrack(index: index, autoplay: true) {
                restorePlaybackPosition(restored)
                return
            }
            loadLog.error("Sitzung konnte nicht wiederhergestellt werden; suche nächsten lesbaren Titel")
        }

        // Beim Start mit aktiver Zufallswiedergabe einen zufaelligen statt des
        // ersten Titels — so beginnt jeder App-Start mit einem anderen Song.
        let start =
            (restoreSession && shuffle && playlist.count > 1)
            ? Int.random(in: 0..<playlist.count)
            : 0
        loadFirstPlayableTrack(startingAt: start, autoplay: true)
    }

    private func restoredSession() -> PlaybackSessionPosition? {
        guard let position = sessionStore.position else { return nil }
        return PlaybackSessionPosition(
            trackID: PlaylistTrackID.migrate(position.trackID, root: library?.root),
            subtune: position.subtune, seconds: position.seconds)
    }

    private func restorePlaybackPosition(_ position: PlaybackSessionPosition, restoreSubtune: Bool = true) {
        if restoreSubtune, position.subtune > 0 { coordinator.setSubtune(sub: position.subtune) }
        if let seconds = position.restoreSeconds { coordinator.seek(seconds: seconds) }
        resolveComputedLengthIfNeeded()
    }
}
