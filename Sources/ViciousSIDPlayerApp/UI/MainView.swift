import SwiftUI
import ViciousSIDPlayerCore
import UniformTypeIdentifiers
import os
import Combine
#if canImport(AppKit)
    import AppKit
#endif

public struct MainView: View {
    @StateObject private var model = MacAppModel()

    public init() {}

    public var body: some View {
        MacPlayerView(
            model: model, coordinator: model.coordinator, listening: model.listening,
            metadataIndex: model.metadataIndex, savedSearches: model.savedSearches,
            playbackOptions: model.playbackOptions, history: model.history)
    }
}

private struct MacPlayerView: View {
    @ObservedObject var model: MacAppModel
    @ObservedObject var coordinator: ViciousCoordinator
    @ObservedObject var listening: ListeningLibraryController
    @ObservedObject var metadataIndex: LibraryMetadataController
    @ObservedObject var savedSearches: SavedLibrarySearchController
    @ObservedObject var playbackOptions: PlaybackOptionsController
    @ObservedObject var history: ListeningHistoryController

    @State private var showCollectionTransfer = false
    @State private var playbackOptionsPresentation: PlaybackOptionsPresentation?
    @State private var audioExportPresentation: AudioExportPresentation?
    @State private var playbackFailure: ViciousCoordinator.PlaybackError?
    @State private var sidebarPage = LibrarySidebarPage.library
    @State private var selectedListeningListID: UUID?
    // Erscheinungsbild-Modus aus den Einstellungen (Auto/Hell/Dunkel). Gleicher
    // UserDefaults-Key wie in SettingsView — Aenderungen dort wirken sofort.
    // "auto" (Default) folgt dem Hell/Dunkel-Modus von macOS.
    @AppStorage(ThemeMode.userDefaultsKey) private var themeModeRaw = ThemeMode.auto.rawValue
    // Aktueller System-Modus (Dark ja/nein); wird ueber die verteilte
    // "AppleInterfaceThemeChangedNotification" live nachgefuehrt (siehe
    // setupMenuNotificationHandlers), damit der Auto-Modus sofort umschaltet.
    @State private var systemPrefersDark = MacPlayerView.systemInterfaceIsDark()
    @State private var volume: Float = 1.0
    @State private var autoNext = true
    // Zufallswiedergabe. @AppStorage sichert den Zustand in UserDefaults, bleibt
    // also ueber App-Neustarts erhalten.
    @AppStorage("shuffleEnabled") private var shuffle = false
    // Breite der linken Playlist-Seitenleiste (anpassbar per Splitter).
    @AppStorage("sidebarWidth") private var sidebarWidth = 240.0
    private var sidebarLayoutWidth: CGFloat { CGFloat(max(180, min(600, sidebarWidth))) }
    // Die Kopfzeile bricht zwischen Controlgruppen um; der Hauptbereich behält Platz für den Scrubber.
    private var fullPlayerMinimumWidth: CGFloat { max(800, sidebarLayoutWidth + 560) }
    // Autoplay-Ordner aus den Einstellungen (Cmd+,). "" = Standard-Ordner.
    // Gleicher UserDefaults-Key wie in SettingsView — Aenderungen dort landen
    // hier sofort (onChange laedt die Playlist neu).
    @AppStorage("autoplayFolderPath") private var autoplayFolderPath = ""
    @AppStorage("songlengthsPath") private var songlengthsPath = ""
    @AppStorage("stilPath") private var stilPath = ""
    // Mini-Player: kompakte Fensterleiste mit Titel und Transport statt des
    // vollen Fensters. Bleibt ueber App-Starts erhalten.
    @AppStorage("miniPlayer") private var miniPlayer = false
    /// Das AppKit-Fenster, in dem diese Ansicht haengt — gebraucht zum
    /// Umschalten der Fenstergroesse. Wird von `WindowAccessor` gemeldet.
    @State private var hostWindow: NSWindow? = nil
    @State private var isPlayerWindowVisible = false
    /// Die Fenstergroesse vor dem Wechsel in den Mini-Player.
    @State private var fullWindowFrame: NSRect? = nil

    // Playlist-Filter: Live-Suche nach Titel + Ordner sowie "nur Favoriten".
    // Beide filtern nur die Anzeige. Eine Hoerfolge aus diesen Treffern startet
    // der Nutzer ausdruecklich ueber „Auswahl“; danach bleibt sie unabhaengig.
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool
    @State private var favoritesOnly = false
    @State private var showFileImporter = false
    @State private var dragOver = false
    private var themeMode: ThemeMode { ThemeMode(storedValue: themeModeRaw) }

    // Effektives Theme: der gespeicherte Modus, im Auto-Fall aufgeloest gegen
    // den aktuellen System-Modus. Alle Farben im Body haengen hieran.
    private var theme: PlayerTheme {
        themeMode.resolvesToDark(systemPrefersDark: systemPrefersDark) ? .dark : .light
    }

    // Liest den macOS-Dark-Mode aus den globalen UserDefaults: der Key
    // "AppleInterfaceStyle" existiert nur im Dark-Modus (Wert "Dark") — im
    // Hell-Modus fehlt er. Zuverlaessiger als NSApp.effectiveAppearance, weil
    // Letzteres unsere eigene appearance-Override widerspiegeln wuerde.
    static func systemInterfaceIsDark() -> Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    // Was der Oeffnen-Dialog anbieten darf: `.sid`-Dateien und Ordner.
    //
    // SIDPLAY registriert denselben Dateisuffix mit einem unabhaengigen UTI.
    // Beide Typen zulassen; der Endungsfilter deckt weitere registrierte Typen
    // ab und funktioniert auch ohne unser registriertes App-Bundle.
    static let openPanelContentTypes: [UTType] = {
        var types = [
            UTType(SidFileType.uti), UTType("org.sidmusic.sidtune"),
            UTType(filenameExtension: SidFileType.fileExtension),
        ].compactMap { $0 }
        if types.isEmpty { types = [.data] }
        return Array(Set(types)) + [.folder]
    }()

    var body: some View {
        let isLight = theme == .light
        let borderCol = isLight ? Color.macLightBorder : Color.macDarkBorder
        let accentCol = isLight ? Color.macLightAccent : Color.macDarkAccent

        ZStack {
            if miniPlayer {
                MacMiniPlayer(
                    model: model, coordinator: coordinator, listening: listening,
                    theme: theme, toggleMiniPlayer: toggleMiniPlayer)
            } else {
                HStack(spacing: 0) {
                    MacLibrarySidebar(
                        model: model, coordinator: coordinator, listening: listening,
                        metadataIndex: metadataIndex, savedSearches: savedSearches, playbackOptions: playbackOptions,
                        history: history, theme: theme, sidebarLayoutWidth: sidebarLayoutWidth,
                        sidebarPage: $sidebarPage,
                        selectedListeningListID: $selectedListeningListID, searchText: $searchText,
                        favoritesOnly: $favoritesOnly, showCollectionTransfer: $showCollectionTransfer,
                        isSearchFocused: $isSearchFocused)
                    SidebarSplitter(
                        width: $sidebarWidth, range: 180.0...600.0,
                        defaultWidth: 240.0, borderCol: borderCol)
                    MacPlayerSurface(
                        model: model, coordinator: coordinator, listening: listening, theme: theme,
                        isPlayerWindowVisible: isPlayerWindowVisible, shuffle: $shuffle, volume: $volume,
                        autoNext: $autoNext, showFileImporter: $showFileImporter,
                        playbackOptionsPresentation: $playbackOptionsPresentation)
                }
                .frame(minWidth: fullPlayerMinimumWidth, minHeight: 540)
            }

            // Meldet das Fenster; unsichtbar und ohne Platzbedarf.
            WindowAccessor { window in
                guard hostWindow !== window else { return }
                hostWindow = window
                updateWindowVisibility()
                // Startet die App im Mini-Player, ist das Fenster noch in
                // voller Groesse — jetzt, wo es bekannt ist, zusammenziehen.
                if miniPlayer { DispatchQueue.main.async { applyMiniPlayerLayout() } }
            }
            .frame(width: 0, height: 0)

            // Drag overlay
            if dragOver {
                Color.black.opacity(0.8)
                    .edgesIgnoringSafeArea(.all)
                    .overlay(
                        Text(CoreLocalization.string(".SID-DATEI HIER ABLEGEN"))
                            .font(.system(size: 20, weight: .bold, design: .monospaced))
                            .foregroundColor(accentCol)
                            .padding()
                            .border(accentCol, width: 2)
                    )
            }

            // Unsichtbarer Button, damit die Leertaste global Play/Pause umschaltet.
            // (Kein Menue-Shortcut, weil die Leertaste dort untypisch waere.)
            Button("") { model.togglePlayPause() }
                .keyboardShortcut(.space, modifiers: [])
                .buttonStyle(PlainButtonStyle())
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onReceive(Self.windowVisibilityEvents) { notification in
            if let window = notification.object as? NSWindow, window !== hostWindow { return }
            updateWindowVisibility()
        }
        .fileImporter(
            isPresented: $showFileImporter,
            // Vorher stand hier `.data` — das heisst „jede Datei" und machte den
            // Dialog nutzlos, weil er auch Bilder und Textdateien anbot.
            // `SidFileType` (Core) haelt Endung und UTI an genau einer Stelle;
            // ueber den exportierten Typ filtert macOS selbst. Ordner bleiben
            // erlaubt, weil die App auch ganze Sammlungen aufnimmt.
            allowedContentTypes: Self.openPanelContentTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                model.handleDroppedURLs(urls)
            case .failure(let error):
                model.errorMessage = CoreLocalization.format("Importfehler: %@", error.localizedDescription)
            }
        }
        .disabled(model.isImportApplying || !model.didFinishCollectionStartup)
        .sheet(isPresented: $showCollectionTransfer) {
            if let collectionTransfer = model.collectionTransfer {
                PersonalCollectionView(controller: collectionTransfer)
            }
        }
        .sheet(item: $audioExportPresentation) { presentation in
            AudioExportView(presentation: presentation)
        }
        .onChange(of: showCollectionTransfer) { shown in
            if !shown { model.closePersonalCollection() }
        }
        .onChange(of: model.isImportApplying) { applying in
            if !applying { model.finishCollectionImport() }
        }
        .onChange(of: listening.isLoaded) { ready in
            if ready { model.listeningBecameReady() }
        }
        .modifier(
            PlaybackOptionsObserver(
                controller: playbackOptions, coordinator: coordinator,
                onConfigurationChange: {
                    model.resolveComputedLengthIfNeeded()
                    model.applyPlaybackOptions()
                    model.updateNowPlayingInfo()
                },
                onFadeChange: model.applyPlaybackOptions,
                onStop: model.stopPlayback,
                onReady: model.resumePendingInitialPlayback)
        )
        .onChange(of: autoNext) { enabled in
            model.autoNext = enabled
            model.applyPlaybackOptions()
        }
        .onChange(of: shuffle) { model.setShuffle($0) }
        .onDrop(of: ["public.file-url"], isTargeted: $dragOver) { providers in
            guard !model.isImportApplying, model.didFinishCollectionStartup else { return false }
            Task {
                let urls = await droppedFileURLs(from: providers)
                if !urls.isEmpty { model.handleDroppedURLs(urls) }
            }
            return true
        }
        .onAppear {
            model.initialize(
                autoplayPath: autoplayFolderPath, songlengthsPath: songlengthsPath,
                stilPath: stilPath, shuffle: shuffle)
            applyAppearance()
        }
        .onChange(of: themeModeRaw) { _ in applyAppearance() }
        // Erst nach der neuen Mindestgröße der Ansicht das Fenster anpassen.
        .onChange(of: miniPlayer) { _ in
            DispatchQueue.main.async { applyMiniPlayerLayout() }
        }
        .onChange(of: autoplayFolderPath) { model.setAutoplayFolder($0) }
        .onChange(of: stilPath) { path in
            model.stilPath = path
            model.loadSTIL()
        }
        .onChange(of: coordinator.isPlaying) { _ in model.updateNowPlayingInfo() }
        .onChange(of: coordinator.isPaused) { _ in model.updateNowPlayingInfo() }
        .onChange(of: coordinator.trackName) { _ in model.updateNowPlayingInfo() }
        .onChange(of: coordinator.clockMode) { _ in model.resolveComputedLengthIfNeeded() }
        .onChange(of: model.currentDuration) { _ in
            model.applyPlaybackOptions()
            model.updateNowPlayingInfo()
        }
        // Subtune gewechselt -> Laenge des neuen Subtunes aufloesen (DB-Array wird
        // per Index gelesen; nur die berechnete Laenge muss neu ermittelt werden).
        .onChange(of: coordinator.currentSubtune) { _ in
            model.resolveComputedLengthIfNeeded()
            model.updateNowPlayingInfo()
        }
        // Songlengths-Datei in den Einstellungen geaendert -> DB neu laden.
        .onChange(of: songlengthsPath) { path in
            model.songlengthsPath = path
            model.loadSonglengthDB()
        }
        .onChange(of: coordinator.isPaused) { _ in model.saveSessionState() }
        .onChange(of: coordinator.elapsedSeconds, perform: model.playbackPositionChanged)
        .onReceive(Self.menuEvents.receive(on: DispatchQueue.main), perform: handleMenuCommand)
        .onReceive(coordinator.$playbackError) { playbackFailure = $0 }
        .alert(
            CoreLocalization.string("Audioausgabe"),
            isPresented: Binding(
                get: { playbackFailure != nil },
                set: { presented in if !presented { playbackFailure = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(playbackFailure?.localizedDescription ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            model.saveSessionState()
        }
        .onReceive(
            DistributedNotificationCenter.default().publisher(
                for: Notification.Name("AppleInterfaceThemeChangedNotification"))
        ) { _ in
            systemPrefersDark = Self.systemInterfaceIsDark()
        }
    }

    private static let menuEvents = Publishers.MergeMany(
        [
            "menuCollectionPage", "menuSearchLibrary", "menuPlayStop", "menuNextTrack", "menuPrevTrack", "menuStop",
            "mediaPlay", "mediaPause", "menuToggleMiniPlayer", "menuToggleTheme", "menuExportAudio", "remoteCommands",
            "openSIDFiles",
        ].map { NotificationCenter.default.publisher(for: Notification.Name($0)) })

    private func handleMenuCommand(_ notification: Notification) {
        switch notification.name.rawValue {
        case "menuCollectionPage":
            guard let page = notification.object as? LibrarySidebarPage,
                canShowCollectionPage
            else { return }
            miniPlayer = false
            sidebarPage = page
            isSearchFocused = false
            hostWindow?.makeKeyAndOrderFront(nil)
        case "menuSearchLibrary":
            guard canShowCollectionPage else { return }
            miniPlayer = false
            sidebarPage = .library
            DispatchQueue.main.async { isSearchFocused = true }
        case "menuPlayStop": model.togglePlayPause()
        case "menuNextTrack": model.playNextTrack()
        case "menuPrevTrack": model.playPreviousTrack()
        case "menuStop": model.stopPlayback()
        case "mediaPlay": model.startPlayback()
        case "mediaPause": model.pausePlayback()
        case "menuToggleMiniPlayer": toggleMiniPlayer()
        case "menuToggleTheme": themeModeRaw = (theme == .light ? ThemeMode.dark : ThemeMode.light).rawValue
        case "menuExportAudio": exportCurrentTrackAsAudio()
        case "remoteCommands": model.drainPendingRemoteCommands()
        case "openSIDFiles": model.drainPendingOpenURLs()
        default: break
        }
    }

    private var canShowCollectionPage: Bool {
        !model.isImportApplying && model.didFinishCollectionStartup
            && hostWindow?.attachedSheet == nil && playbackOptionsPresentation == nil
    }

    // Die Provider liefern ihre Ergebnisse unabhängig voneinander. Die URLs
    // werden auf dem Hauptaktor in der ursprünglichen Reihenfolge gesammelt.
    private func droppedFileURLs(from providers: [NSItemProvider]) async -> [URL] {
        let loads = providers.map { provider in
            Task { @MainActor in
                await withCheckedContinuation { continuation in
                    provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, error in
                        let url = DropURLDecoder.url(fromItem: item)
                        if url == nil {
                            loadLog.error(
                                "Datei-URL konnte nicht gelesen werden: \(String(describing: error), privacy: .private)"
                            )
                        }
                        continuation.resume(returning: url)
                    }
                }
            }
        }
        var urls: [URL] = []
        for load in loads {
            if let url = await load.value { urls.append(url) }
        }
        return urls
    }

    private static let windowVisibilityEvents = Publishers.MergeMany(
        [
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
            NSApplication.didHideNotification, NSApplication.didUnhideNotification,
        ].map { NotificationCenter.default.publisher(for: $0) })

    private func updateWindowVisibility() {
        // Ein inaktives Fenster kann sichtbar bleiben; entscheidend sind
        // Verdeckung, Minimierung und Ausblenden, nicht der Tastaturfokus.
        let visible =
            hostWindow?.occlusionState.contains(.visible) == true
            && hostWindow?.isMiniaturized == false && !NSApp.isHidden
        isPlayerWindowVisible = visible
        coordinator.setUIUpdateInterval(visible ? 0.1 : 1.0)
    }

    // MARK: - Mini-Player

    /// Die kompakte Fassung des Fensters: Titel, Transport, Spielzeit.
    ///
    /// Gedacht fuer den Betrieb nebenher — das grosse Fenster mit Playlist und
    /// Oszilloskop braucht dafuer niemand. Umgeschaltet wird ueber das Menue
    /// „Wiedergabe" (Cmd+Alt+M) oder den Pfeil rechts in der Leiste; das Fenster
    /// schrumpft dabei und nimmt beim Zurueckschalten wieder seine alte Groesse
    /// an (`applyMiniPlayerLayout`).
    private func toggleMiniPlayer() {
        miniPlayer.toggle()
    }

    /// Zieht das Fenster auf die Groesse der gewaehlten Ansicht.
    ///
    /// Die volle Groesse wird beim Wechsel in den Mini-Player gemerkt und beim
    /// Zurueckschalten wieder gesetzt — sonst muesste der Nutzer sein Fenster
    /// jedes Mal neu aufziehen. Verankert wird oben links, damit die Leiste dort
    /// stehen bleibt, wo vorher der Fensterkopf war, statt nach unten zu
    /// wandern.
    private func applyMiniPlayerLayout() {
        guard let window = hostWindow else { return }
        if miniPlayer {
            if fullWindowFrame == nil { fullWindowFrame = window.frame }
            var frame = window.frame
            let height: CGFloat = 64 + (window.frame.height - window.contentLayoutRect.height)
            frame.origin.y = window.frame.maxY - height
            frame.size = NSSize(width: max(420, min(760, frame.width)), height: height)
            window.setFrame(frame, display: true, animate: true)
        } else if var full = fullWindowFrame {
            // Wurde die App im Mini-Player beendet, ist die gemerkte Groesse
            // die der Leiste. Die volle Ansicht verlangt aber ihre Mindestbreite
            // samt Seitenleiste — sonst zoege AppKit das Fenster gleich wieder auf und
            // die gemerkte Position waere fuer die Katz.
            full.size.width = max(full.width, fullPlayerMinimumWidth)
            full.size.height = max(full.height, 560)
            window.setFrame(full, display: true, animate: true)
            fullWindowFrame = nil
        }
    }

    // Erzwingt die AppKit-Fenster-/Control-Darstellung passend zum App-Theme.
    // Ohne das rendern System-Controls (Picker, Toggle) im Hell-Modus dunklen Text
    // auf dem dunklen App-Hintergrund — "schwarz auf schwarz", unlesbar. So folgt
    // die gesamte Fensterdarstellung (auch die Titelleiste) dem gewaehlten Theme.
    // Im Auto-Modus wird die Override entfernt (nil) — dann folgt AppKit dem
    // System selbst, und unsere SwiftUI-Farben folgen via systemPrefersDark.
    private func applyAppearance() {
        #if canImport(AppKit)
            switch themeMode {
            case .auto: NSApplication.shared.appearance = nil
            case .light: NSApplication.shared.appearance = NSAppearance(named: .aqua)
            case .dark: NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
            }
        #endif
    }

    private func exportCurrentTrackAsAudio() {
        guard let track = model.playlist.track(at: model.currentTrackIdx) else {
            model.errorMessage = CoreLocalization.string("Kein Track für den Audio-Export ausgewählt.")
            return
        }
        func sources(_ entries: [ListeningEntry]) -> [AudioExportSource] {
            entries.compactMap { entry in
                entry.url(relativeTo: model.library?.root, allowExternal: true).map {
                    AudioExportSource(url: $0, subtune: entry.subtune)
                }
            }
        }
        var choices = [
            AudioExportChoice(
                id: 0, title: CoreLocalization.string("Aktueller Subtune"),
                sources: [AudioExportSource(url: track.url, subtune: coordinator.currentSubtune)],
                slice: coordinator.playbackLoop.range),
            AudioExportChoice(
                id: 1, title: CoreLocalization.string("Alle Subtunes dieses Titels"),
                sources: [AudioExportSource(url: track.url)]),
        ]
        if let queue = listening.queue, !queue.items.isEmpty {
            choices.append(
                AudioExportChoice(id: 2, title: CoreLocalization.string("Hörfolge"), sources: sources(queue.items)))
        }
        let visible = LibrarySearchSelection.entries(
            in: model.playlist, scope: .visible(searchText: searchText, favoritesOnly: favoritesOnly),
            favorites: model.favorites, records: metadataIndex.records, duration: model.knownLibraryDuration,
            heard: { history.hasHeard(md5: $0.md5) })
        if !visible.isEmpty {
            choices.append(
                AudioExportChoice(
                    id: 3, title: CoreLocalization.string("Sichtbare Bibliothek"), sources: sources(visible)))
        }
        if let id = selectedListeningListID, let list = listening.activeLists.first(where: { $0.id == id }) {
            choices.append(AudioExportChoice(id: 4, title: list.displayName, sources: sources(list.entries)))
        }
        audioExportPresentation = AudioExportPresentation(
            choices: choices,
            durations: AudioExportDurationContext(
                resolver: model.lengthResolver, database: model.songlengthDB,
                settings: playbackOptions.document, clockMode: coordinator.clockMode),
            options: AudioExportOptions(
                modelOverride: coordinator.modelOverride, clockMode: coordinator.clockMode,
                filterEnabled: coordinator.filterEnabled, fadeOutSeconds: playbackOptions.document.fadeOutSeconds),
            analysisMix: coordinator.analysisMix)
    }

}
