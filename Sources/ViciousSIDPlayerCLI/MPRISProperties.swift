#if os(Linux)
    import ViciousSIDPlayerCore

    struct MPRISProperties {
        let controller: PlayerController

        /// Alle Properties eines Interfaces, in stabiler Reihenfolge.
        func values(of interface: String) -> [(String, MPRISValue)] {
            switch interface {
            case MPRIS.rootInterface:
                return [
                    ("CanQuit", .boolean(true)),
                    // Kein Fenster, nichts nach vorn zu holen — siehe `Raise`.
                    ("CanRaise", .boolean(false)),
                    ("HasTrackList", .boolean(false)),
                    ("Identity", .string("Vicious SID Player")),
                    // Wir spielen nur lokale Dateien, die uns die Kommandozeile
                    // uebergibt: Der Desktop darf uns also nichts oeffnen lassen.
                    ("SupportedUriSchemes", .stringArray([])),
                    ("SupportedMimeTypes", .stringArray(["audio/prs.sid"])),
                ]

            case MPRIS.playerInterface:
                let canSwitch = controller.subtunesCount > 1
                return [
                    ("PlaybackStatus", .string(controller.state.rawValue)),
                    ("Metadata", metadata()),
                    // Ohne Positionsmessung bietet das CLI weder Fortschritt noch Seek.
                    ("Position", .int64(0)),
                    ("Rate", .double(1.0)),
                    ("MinimumRate", .double(1.0)),
                    ("MaximumRate", .double(1.0)),
                    // Fest auf voller Lautstaerke: Der Sink mischt nicht, das erledigt
                    // der Desktop-Mixer (siehe PlayerController.init).
                    ("Volume", .double(1.0)),
                    ("CanGoNext", .boolean(canSwitch)),
                    ("CanGoPrevious", .boolean(canSwitch)),
                    ("CanPlay", .boolean(true)),
                    ("CanPause", .boolean(true)),
                    ("CanSeek", .boolean(false)),
                    ("CanControl", .boolean(true)),
                ]

            default:
                return []
            }
        }

        /// Eine einzelne Property, oder `nil`, wenn es sie hier nicht gibt.
        func value(interface: String, name: String) -> MPRISValue? {
            values(of: interface).first { $0.0 == name }?.1
        }

        private func metadata() -> MPRISValue {
            let subtune = controller.currentSubtune
            let count = controller.subtunesCount

            // Der Subtune macht den Titelwechsel für das Sound-Applet sichtbar.
            let trackID = "/org/mpris/MediaPlayer2/vicious_sid/subtune\(subtune)"

            var title = controller.metadata.title
            if title.isEmpty { title = CoreLocalization.string("Unbekannter Titel") }
            if count > 1 {
                title += " (Subtune \(subtune + 1)/\(count))"
            }

            let author = controller.metadata.author
            let artists: [String] = author.isEmpty ? [] : [author]

            return .dictionary([
                ("mpris:trackid", .objectPath(trackID)),
                ("xesam:title", .string(title)),
                ("xesam:artist", .stringArray(artists)),
            ])
        }

        // Die Fähigkeiten sind durch die SID-Datei festgelegt. Bei Wiedergabe- und
        // Subtune-Wechsel ändern sich nur Status und Metadaten.
        func changes() -> [(String, MPRISValue)] {
            [
                ("PlaybackStatus", .string(controller.state.rawValue)),
                ("Metadata", metadata()),
            ]
        }
    }
#endif
