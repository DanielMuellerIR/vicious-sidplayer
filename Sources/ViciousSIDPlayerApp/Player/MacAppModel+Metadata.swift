import Foundation
import OSLog
import ViciousSIDPlayerCore

extension MacAppModel {

    var currentSTILInfo: STILInfo? {
        guard let track = playlist.track(at: currentTrackIdx) else { return nil }
        return stilDB?.info(
            forFileURL: track.url, hvscRoot: stilRoot,
            relativePath: track.isExternal ? track.url.lastPathComponent : track.id,
            subtune: coordinator.currentSubtune)
    }

    // Effektive Dauer des aktuellen Subtunes — bestimmt Scrubber, Auto-Next,
    // Now-Playing und Audio-Export-Dauer. Die Leiter aus den bekannten Quellen steht im
    // Core, damit Mac und iPhone nicht auseinanderlaufen.
    var currentDurationResolution: SongLengthSelection.Resolution {
        SongLengthSelection.resolve(
            databaseLengths: currentTrackLengths, subtune: coordinator.currentSubtune,
            computed: computedLength, personalDuration: personalDuration, fallback: fallbackDuration,
            embeddedLengths: currentEmbeddedLengths)
    }
    var currentDuration: Double { currentDurationResolution.seconds }
    var currentDurationHelp: String {
        switch currentDurationResolution.source {
        case .personal: return CoreLocalization.string("Persönliche Endzeit")
        case .database: return CoreLocalization.string("Songlänge aus der HVSC-Datenbank")
        case .embedded: return CoreLocalization.string("Songlänge aus der SID-Datei")
        case .computed: return CoreLocalization.string("Songlänge berechnet (Tune endet in Stille)")
        case .fallback: return CoreLocalization.string("Keine Songlänge bekannt — Standard-Limit")
        }
    }

    var personalDuration: Double? {
        playbackOptions.document.endTime(md5: currentMD5, subtune: coordinator.currentSubtune)
    }
    func loadSonglengthDB() {
        songlengthLoadTask?.cancel()
        let configured = songlengthsPath
        let autoplayPath = autoplayFolderPath
        songlengthLoadTask = Task(priority: .utility) { [weak self, libraryReader] in
            let database = await libraryReader.songlengths(configuredPath: configured, autoplayPath: autoplayPath)
            guard let self, !Task.isCancelled else { return }
            songlengthLoadTask = nil
            songlengthDB = database
            if let md5 = currentMD5 {
                currentTrackLengths = database?.lengths(forMD5: md5)
                resolveComputedLengthIfNeeded()
            }
            if let database { loadLog.info("Songlengths-DB geladen: \(database.count, privacy: .public) Einträge") }
        }
    }

    func loadSTIL() {
        stilLoadTask?.cancel()
        let configured = stilPath
        let autoplayPath = autoplayFolderPath
        stilLoadTask = Task(priority: .utility) { [weak self, libraryReader] in
            let (database, root) = await libraryReader.stil(configuredPath: configured, autoplayPath: autoplayPath)
            guard let self, !Task.isCancelled else { return }
            stilLoadTask = nil
            stilRoot = root
            stilDB = database
            if let database { loadLog.info("STIL geladen: \(database.count, privacy: .public) Titel") }
        }
    }

    func resolveComputedLengthIfNeeded() {
        lengthEstimation.resolve(
            md5: currentMD5, subtune: coordinator.currentSubtune,
            databaseLengths: currentTrackLengths, fileURL: playlist.track(at: currentTrackIdx)?.url,
            clockMode: coordinator.clockMode, personalDuration: personalDuration,
            embeddedLengths: currentEmbeddedLengths,
            currentTrack: { [weak self] in (self?.currentMD5, self?.coordinator.currentSubtune ?? 0) },
            update: { [weak self] in self?.computedLength = $0 })
    }

    func cancelLengthEstimate() {
        lengthEstimation.cancel()
    }
}
