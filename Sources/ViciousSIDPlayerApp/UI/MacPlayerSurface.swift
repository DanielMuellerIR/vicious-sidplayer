import SwiftUI
import ViciousSIDPlayerCore

struct MacPlayerSurface: View {
    @ObservedObject var model: MacAppModel
    @ObservedObject var coordinator: ViciousCoordinator
    @ObservedObject var listening: ListeningLibraryController
    let theme: PlayerTheme
    let isPlayerWindowVisible: Bool
    @Binding var shuffle: Bool
    @Binding var volume: Float
    @Binding var autoNext: Bool
    @Binding var showFileImporter: Bool
    @Binding var playbackOptionsPresentation: PlaybackOptionsPresentation?

    var body: some View {
        let isLight = theme == .light
        let bgSecondary = isLight ? Color.macLightSidebar : Color.macDarkSidebar
        let borderCol = isLight ? Color.macLightBorder : Color.macDarkBorder
        let textCol = isLight ? Color.macLightText : Color.macDarkText
        let textSecCol = isLight ? Color.macLightSecondary : Color.macDarkSecondary
        let accentCol = isLight ? Color.macLightAccent : Color.macDarkAccent

        VStack(spacing: 0) {
            // Controls View
            PlayerControlsLayout {
                trackHeaderControls(textCol: textCol, textSecCol: textSecCol)
                soundHeaderControls
                subtuneHeaderControls(textCol: textCol, accentCol: accentCol)
                transportHeaderControls(textCol: textCol, textSecCol: textSecCol, accentCol: accentCol)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(bgSecondary)

            Divider()
                .background(borderCol)

            // Scrubber Bar
            HStack(spacing: 12) {
                Text(formatTime(coordinator.elapsedSeconds))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(textSecCol)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 44)

                Slider(
                    value: Binding(
                        get: { min(coordinator.elapsedSeconds, model.currentDuration) },
                        set: { val in model.seek(to: val) }
                    ), in: 0...model.currentDuration
                )
                .accentColor(accentCol)
                .accessibilityLabel(CoreLocalization.string("Wiedergabeposition"))
                .accessibilityValue(
                    CoreLocalization.format(
                        "%@ von %@", formatTime(coordinator.elapsedSeconds), formatTime(model.currentDuration))
                )
                .help(
                    CoreLocalization.string(
                        "Position — auch im pausierten oder gestoppten Zustand nutzbar; Play startet dann von hier"))

                // Bekannte Songlänge aus persönlicher Vorgabe, HVSC, Datei oder Berechnung.
                Text(formatTime(model.currentDuration))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(textSecCol)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 44)
                    .help(model.currentDurationHelp)

                Text("VOL:")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(textSecCol)

                Slider(value: $volume, in: 0...1.0)
                    .accessibilityLabel(CoreLocalization.string("Lautstärke"))
                    .accessibilityValue(CoreLocalization.format("%@ Prozent", Int(volume * 100)))
                    .accentColor(accentCol)
                    .frame(width: 70)
                    .onChange(of: volume) { val in
                        model.volume = val
                        coordinator.setVolume(val)
                    }
                    .help(CoreLocalization.string("Lautstärke"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(bgSecondary)

            Divider()
                .background(borderCol)

            PlaybackLoopControls(coordinator: coordinator)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(bgSecondary)
            Divider().background(borderCol)

            // Canvas visualizer
            OscilloscopeView(coordinator: coordinator, theme: theme, isVisible: isPlayerWindowVisible)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(isLight ? Color.macLightSurface : Color.macDarkSurface)
    }

    private var canNavigateListeningEntries: Bool {
        (listening.queue?.items.count ?? model.playlist.count) > 1
    }

    // Der Ausschnitt der Playlist, den das Titelmenue oben zeigt. Die Rechnung
    // steht im Core (`PlaylistMenuWindow`) und ist dort getestet.
    private var tuneMenuIndices: [Int] {
        PlaylistMenuWindow.indices(count: model.playlist.count, anchor: model.currentTrackIdx)
    }

    @ViewBuilder private func trackHeaderControls(textCol: Color, textSecCol: Color) -> some View {
        HStack(spacing: 10) {
            Text(CoreLocalization.string("TITEL:"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(textSecCol)
                .fixedSize()

            // Einträge auf die Umgebung des laufenden Titels begrenzen.
            // SwiftUI baut das ganze Menü auch bei großen Bibliotheken auf.
            Menu {
                ForEach(tuneMenuIndices, id: \.self) { idx in
                    if let track = model.playlist.track(at: idx) {
                        Button(track.name) { model.selectTrack(at: idx) }
                    }
                }
                if model.playlist.count > PlaylistMenuWindow.defaultLimit {
                    Divider()
                    Text(
                        CoreLocalization.format(
                            "… %@ weitere Titel: links in der Liste suchen",
                            model.playlist.count - PlaylistMenuWindow.defaultLimit)
                    )
                }
            } label: {
                Text(model.playlist.track(at: model.currentTrackIdx)?.name ?? CoreLocalization.string("— Auswählen —"))
                    .lineLimit(1)
            }
            // Der Titel darf nachgeben; Beschriftungen und Aktionsknöpfe bleiben vollständig.
            .frame(minWidth: 150, idealWidth: 260, maxWidth: 260)
            .help(CoreLocalization.string("Titel wählen"))

            Button(CoreLocalization.string("Öffnen…")) {
                showFileImporter = true
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(textCol)
            // Beschriftung nie wegkuerzen: Ein Knopf ohne Aufschrift
            // sagt nichts mehr.
            .fixedSize()
            .help(CoreLocalization.string("SID-Datei(en) öffnen"))

            Toggle(CoreLocalization.string("AUTO WEITER"), isOn: $autoNext)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(textCol)
                .fixedSize()  // "AUTO NEXT" einzeilig, kein haesslicher Umbruch
                .help(
                    CoreLocalization.string(
                        "Am Ende zum nächsten Eintrag der Hörfolge. Dateieinträge spielen vorher ihre weiteren Subtunes."
                    ))

            Button {
                playbackOptionsPresentation = PlaybackOptionsPresentation(
                    target: model.currentMD5.map {
                        PlaybackEndTimeTarget(
                            md5: $0, subtune: coordinator.currentSubtune, title: coordinator.trackName)
                    })
            } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 24, height: 24)
            }
            .accessibilityLabel(CoreLocalization.string("Wiedergabeoptionen"))
            .accessibilityIdentifier("playback-options")
            .help(CoreLocalization.string("Repeat, Fadeout, eigene Endzeiten und Einschlaftimer"))
            .popover(item: $playbackOptionsPresentation) { presentation in
                PlaybackOptionsView(controller: model.playbackOptions, target: presentation.target)
            }

        }
    }

    @ViewBuilder private var soundHeaderControls: some View {
        HStack(spacing: 10) {
            // SID-Chip-Modell: Auto folgt der Datei-Praeferenz, 6581/8580
            // erzwingen das jeweilige Modell (viele Tunes klingen nur auf
            // dem richtigen Chip korrekt). Wirkt live auf den laufenden Song.
            Picker(
                "",
                selection: Binding(
                    get: { coordinator.modelOverride ?? 0 },  // 0 = Auto
                    set: {
                        model.observeHistory(force: true, playing: false)
                        coordinator.setModelOverride($0 == 0 ? nil : $0)
                    }
                )
            ) {
                Text("SID: Auto").tag(0)
                Text("6581").tag(6581)
                Text("8580").tag(8580)
            }
            .pickerStyle(DefaultPickerStyle())
            .frame(width: 110)
            .accessibilityLabel(CoreLocalization.string("SID-Chip-Modell"))
            .help(CoreLocalization.string("SID-Chip-Modell — Auto folgt der Datei"))

            Picker(
                CoreLocalization.string("C64-Takt"),
                selection: Binding(
                    get: { coordinator.clockMode },
                    set: {
                        model.observeHistory(force: true, playing: false)
                        coordinator.setClockMode($0)
                    }
                )
            ) {
                Text("Auto: \(SidClockMode.auto.resolve(coordinator.clockPreference).label)").tag(SidClockMode.auto)
                Text("PAL").tag(SidClockMode.pal)
                Text("NTSC").tag(SidClockMode.ntsc)
            }
            .labelsHidden()
            .frame(width: 120)
            .accessibilityIdentifier("clock-mode")
            .help(
                CoreLocalization.format(
                    "C64-Takt — Datei: %@. Auto verwendet bei unklarer Angabe PAL.", coordinator.clockPreference.label))

        }
    }

    @ViewBuilder private func subtuneHeaderControls(textCol: Color, accentCol: Color) -> some View {
        // Subtune-Umschaltung: eine SID-Datei kann mehrere Songs
        // ("Subtunes") enthalten. "2/5" = Subtune 2 von 5. Die Pfeile
        // schalten zum vorigen/naechsten Subtune (Akzentfarbe = klickbar).
        if coordinator.subtunesCount > 1 {
            HStack(spacing: 8) {
                Button(action: {
                    let prev = (coordinator.currentSubtune - 1 + coordinator.subtunesCount) % coordinator.subtunesCount
                    model.setPlaybackSubtune(prev, updateQueue: true)
                }) {
                    Image(systemName: "chevron.left.circle.fill")
                        .font(.system(size: 16))
                }
                .buttonStyle(BorderlessButtonStyle())
                .foregroundColor(accentCol)
                .accessibilityLabel(CoreLocalization.string("Vorheriger Subtune"))
                .accessibilityValue(
                    CoreLocalization.format(
                        "Subtune %@ von %@", coordinator.currentSubtune + 1, coordinator.subtunesCount)
                )
                .help(CoreLocalization.string("Vorheriger Subtune"))

                Text("\(coordinator.currentSubtune + 1)/\(coordinator.subtunesCount)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(textCol)
                    .fixedSize()  // Zahl nie wegkuerzen, auch bei engem Balken
                    .help(CoreLocalization.string("Subtune — ein Song innerhalb dieser SID-Datei"))

                Button(action: {
                    let next = (coordinator.currentSubtune + 1) % coordinator.subtunesCount
                    model.setPlaybackSubtune(next, updateQueue: true)
                }) {
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.system(size: 16))
                }
                .buttonStyle(BorderlessButtonStyle())
                .foregroundColor(accentCol)
                .accessibilityLabel(CoreLocalization.string("Nächster Subtune"))
                .accessibilityValue(
                    CoreLocalization.format(
                        "Subtune %@ von %@", coordinator.currentSubtune + 1, coordinator.subtunesCount)
                )
                .help(CoreLocalization.string("Nächster Subtune"))
            }
            .padding(.horizontal, 4)
        }

    }

    @ViewBuilder private func transportHeaderControls(textCol: Color, textSecCol: Color, accentCol: Color) -> some View
    {
        // Transport: Shuffle · Vorheriger Titel · 15 s zurueck · Play/Pause · 30 s vor · Naechster Titel · Stop.
        HStack(spacing: 12) {
            Button(action: { shuffle.toggle() }) {
                Image(systemName: "shuffle").font(.system(size: 15))
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(shuffle ? accentCol : textSecCol)
            .help(
                shuffle
                    ? CoreLocalization.string("Zufallswiedergabe: an")
                    : CoreLocalization.string("Zufallswiedergabe: aus")
            )
            .accessibilityIdentifier("listening-shuffle")
            .accessibilityLabel(CoreLocalization.string("Zufallswiedergabe"))
            .accessibilityValue(shuffle ? CoreLocalization.string("An") : CoreLocalization.string("Aus"))

            Button(action: { model.playPreviousTrack() }) {
                Image(systemName: "backward.end.fill").font(.system(size: 14))
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(canNavigateListeningEntries ? textCol : textSecCol.opacity(0.35))
            .disabled(!canNavigateListeningEntries)
            .accessibilityLabel(CoreLocalization.string("Vorheriger Eintrag der Hörfolge"))
            .help(CoreLocalization.string("Vorheriger Eintrag der Hörfolge (⌘←)"))
            .accessibilityIdentifier("previous-listening-entry")

            Button(action: { model.skip(by: -15) }) {
                Image(systemName: "gobackward.15").font(.system(size: 16))
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(textCol)
            .accessibilityLabel(CoreLocalization.string("15 Sekunden zurück"))
            .help(CoreLocalization.string("15 Sekunden zurück"))

            Button(action: { model.togglePlayPause() }) {
                Image(systemName: coordinator.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18))
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(coordinator.isPlaying ? accentCol : .green)
            .accessibilityLabel(coordinator.isPlaying ? "Pause" : CoreLocalization.string("Abspielen"))
            .help(coordinator.isPlaying ? "Pause" : CoreLocalization.string("Abspielen"))

            Button(action: { model.skip(by: 30) }) {
                Image(systemName: "goforward.30").font(.system(size: 16))
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(textCol)
            .accessibilityLabel(CoreLocalization.string("30 Sekunden vor"))
            .help(CoreLocalization.string("30 Sekunden vor"))

            Button(action: { model.playNextTrack() }) {
                Image(systemName: "forward.end.fill").font(.system(size: 14))
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(canNavigateListeningEntries ? textCol : textSecCol.opacity(0.35))
            .disabled(!canNavigateListeningEntries)
            .accessibilityLabel(CoreLocalization.string("Nächster Eintrag der Hörfolge"))
            .help(CoreLocalization.string("Nächster Eintrag der Hörfolge (⌘→)"))
            .accessibilityIdentifier("next-listening-entry")

            Button(action: { model.stopPlayback() }) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 14))
                    .offset(y: 2)  // wirkte optisch zu hoch — 2 px tiefer
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(.red)
            .accessibilityLabel(CoreLocalization.string("Stopp"))
            .help(CoreLocalization.string("Stopp (zurück an den Anfang)"))
        }
    }
    private func formatTime(_ sec: Double) -> String {
        PlaytimeFormat.string(sec)
    }
}
