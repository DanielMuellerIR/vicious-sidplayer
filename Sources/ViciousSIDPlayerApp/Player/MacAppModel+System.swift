import AppKit
import Foundation
import MediaPlayer
import OSLog
import ViciousSIDPlayerCore

extension MacAppModel {
    func setupMediaRemoteCommands() {
        guard !mediaCommandsConfigured else { return }
        mediaCommandsConfigured = true

        let center = MPRemoteCommandCenter.shared()
        center.togglePlayPauseCommand.addTarget { _ in
            NotificationCenter.default.post(name: NSNotification.Name("menuPlayStop"), object: nil)
            return .success
        }
        center.playCommand.addTarget { _ in
            NotificationCenter.default.post(name: NSNotification.Name("mediaPlay"), object: nil)
            return .success
        }
        center.pauseCommand.addTarget { _ in
            NotificationCenter.default.post(name: NSNotification.Name("mediaPause"), object: nil)
            return .success
        }
        center.stopCommand.addTarget { _ in
            NotificationCenter.default.post(name: NSNotification.Name("menuStop"), object: nil)
            return .success
        }
        center.nextTrackCommand.addTarget { _ in
            NotificationCenter.default.post(name: NSNotification.Name("menuNextTrack"), object: nil)
            return .success
        }
        center.previousTrackCommand.addTarget { _ in
            NotificationCenter.default.post(name: NSNotification.Name("menuPrevTrack"), object: nil)
            return .success
        }
    }

    // Haelt die "Now Playing"-Infos des Systems aktuell (Titel, Komponist, Dauer,
    // Position, laeuft/pausiert) — Voraussetzung dafuer, dass die Media-Tasten an
    // diese App geroutet werden. Ohne echte Songlength-DB dient fallbackDuration als Dauer.
    func updateNowPlayingInfo() {
        let infoCenter = MPNowPlayingInfoCenter.default()
        guard currentTrackIdx >= 0 else {
            infoCenter.nowPlayingInfo = nil
            infoCenter.playbackState = .stopped
            return
        }
        infoCenter.nowPlayingInfo = [
            MPMediaItemPropertyTitle: coordinator.trackName,
            MPMediaItemPropertyArtist: coordinator.composer,
            MPMediaItemPropertyPlaybackDuration: currentDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: coordinator.elapsedSeconds,
            MPNowPlayingInfoPropertyPlaybackRate: coordinator.isPlaying ? 1.0 : 0.0,
        ]
        infoCenter.playbackState = coordinator.isPlaying ? .playing : (coordinator.isPaused ? .paused : .stopped)
    }

    // Zieht die vom AppDelegate gepufferten Open-URLs und laedt sie wie ein Drop.
    /// Arbeitet die per URL-Schema hereingereichten Fernsteuerbefehle ab.
    ///
    /// Geprueft sind sie schon (`RemoteCommand.parse` im Core) — hier bleibt nur
    /// das Ausfuehren. Was das Schema kann und was bewusst nicht, steht dort.
    func drainPendingRemoteCommands() {
        guard didFinishCollectionStartup, !isImportApplying else { return }
        let commands = AppDelegate.pendingCommands
        AppDelegate.pendingCommands = []
        guard !commands.isEmpty else { return }
        loadLog.info("Fernsteuerung: \(commands.count, privacy: .public) Befehl(e)")
        for command in commands { perform(command) }
    }

    func perform(_ command: RemoteCommand) {
        switch command {
        case .play:
            startPlayback()
        case .pause:
            pausePlayback()
        case .playPause:
            togglePlayPause()
        case .stop:
            stopPlayback()
        case .next:
            playNextTrack()
        case .previous:
            playPreviousTrack()
        case .seek(let seconds):
            // Nicht ueber das Ende hinaus: Der Positionsregler kennt dieselbe
            // Grenze, und ein Sprung dahinter liesse den Titel sofort enden.
            seek(to: min(seconds, currentDuration))
        case .subtune(let index):
            // setSubtune prueft den Bereich gegen die Datei selbst.
            setPlaybackSubtune(index, updateQueue: true)
            resolveComputedLengthIfNeeded()
        case .track(let id):
            // Nur was wirklich in der Liste steht. Ein unbekannter Pfad wird
            // ignoriert statt geraten — es sei denn, der erste Bibliotheks-Scan
            // laeuft noch. Die Entscheidung selbst steht im Core und ist dort
            // getestet.
            switch RemoteCommand.resolveTrack(
                index: playlist.index(forID: id),
                isScanningLibrary: isScanningLibrary)
            {
            case .select(let index):
                pendingTrackCommandID = nil
                selectTrack(at: index, replacingTransition: true)
            case .deferUntilScanFinished:
                pendingTrackCommandID = id
                loadLog.info("Fernsteuerung: Titel wird nach dem Bibliotheks-Scan erneut gesucht")
            case .unknown:
                loadLog.error("Fernsteuerung: Titel nicht in der Liste (\(id, privacy: .private(mask: .hash)))")
            }
        }
    }

    func drainPendingOpenURLs() {
        guard didFinishCollectionStartup, !isImportApplying else { return }
        let urls = AppDelegate.pendingURLs
        AppDelegate.pendingURLs = []
        loadLog.info("drainPendingOpenURLs: \(urls.count, privacy: .public) URL(s)")
        if !urls.isEmpty {
            // Ein per Doppelklick/"Oeffnen mit" geoeffnetes File hat Vorrang: den
            // Transition-Debounce zuruecksetzen, sonst weist loadTrack die Auswahl
            // beim Kaltstart ab (loadLocalAudioFolder hat ihn gerade gesetzt) und
            // die Datei landet zwar in der Liste, wird aber nicht ausgewaehlt.
            handleDroppedURLs(urls)
        }
    }

}
