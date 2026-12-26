import SwiftUI
import ViciousSIDPlayerCore

struct MacLibrarySidebar: View {
    @ObservedObject var model: MacAppModel
    @ObservedObject var coordinator: ViciousCoordinator
    @ObservedObject var listening: ListeningLibraryController
    @ObservedObject var metadataIndex: LibraryMetadataController
    @ObservedObject var savedSearches: SavedLibrarySearchController
    @ObservedObject var playbackOptions: PlaybackOptionsController
    @ObservedObject var history: ListeningHistoryController
    let theme: PlayerTheme
    let sidebarLayoutWidth: CGFloat
    @Binding var sidebarPage: LibrarySidebarPage
    @Binding var selectedListeningListID: UUID?
    @Binding var searchText: String
    @Binding var favoritesOnly: Bool
    @Binding var showCollectionTransfer: Bool
    var isSearchFocused: FocusState<Bool>.Binding

    @AppStorage("sidebarShowsFolders") private var showFolderTree = false
    @State private var showListeningNameSheet = false
    @State private var listeningName = ""
    @State private var creatingListeningEntries: [ListeningEntry] = []
    @State private var renamingListeningListID: UUID?
    @State private var showListeningSubtuneSheet = false
    @State private var editingListeningListID: UUID?
    @State private var editingListeningEntryID: UUID?
    @State private var editingListeningTitle = ""
    @State private var editingListeningSubtune = 1
    @State private var editingListeningSubtuneCount = 1

    var body: some View {
        let isLight = theme == .light
        let bgSecondary = isLight ? Color.macLightSidebar : Color.macDarkSidebar
        let borderCol = isLight ? Color.macLightBorder : Color.macDarkBorder
        let textCol = isLight ? Color.macLightText : Color.macDarkText
        let textSecCol = isLight ? Color.macLightSecondary : Color.macDarkSecondary
        VStack(alignment: .leading, spacing: 0) {
            // Premium App Header / Icon
            HStack(spacing: 12) {
                ViciousAppIconOverlay()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vicious SID Player")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(textCol)
                    Text(CoreLocalization.string("Native macOS App"))
                        .font(.system(size: 11))
                        .foregroundColor(textSecCol)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()
                .background(borderCol)

            Picker(CoreLocalization.string("Sammlungsansicht"), selection: $sidebarPage) {
                sidebarTab(CoreLocalization.string("Musik"), symbol: "music.note.list").tag(LibrarySidebarPage.library)
                sidebarTab(CoreLocalization.string("Listen"), symbol: "list.bullet.rectangle").tag(
                    LibrarySidebarPage.lists)
                sidebarTab(CoreLocalization.string("Folge"), symbol: "text.line.first.and.arrowtriangle.forward").tag(
                    LibrarySidebarPage.queue)
                sidebarTab(CoreLocalization.string("Verlauf"), symbol: "clock.arrow.circlepath").tag(
                    LibrarySidebarPage.history)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .labelsHidden()
            .accessibilityIdentifier("library-sidebar-tabs")
            .padding(.horizontal, 10)
            .padding(.top, 10)

            Button(action: openPersonalCollection) {
                Label(CoreLocalization.string("Sammlungsdaten …"), systemImage: "arrow.left.arrow.right")
            }
            .buttonStyle(.borderless).font(.caption)
            .accessibilityLabel(CoreLocalization.string("Persönliche Sammlungsdaten"))
            .accessibilityIdentifier("collection-open")
            .padding(.horizontal, 12).padding(.vertical, 6)
            .disabled(model.library == nil)

            if sidebarPage == .library {
                librarySidebarContent
            } else if sidebarPage == .history {
                ListeningHistoryView(
                    controller: history, currentReference: model.currentHistoryReference,
                    currentTitle: coordinator.trackName, position: coordinator.elapsedSeconds, isLight: isLight,
                    onPlay: model.playHistoryReference,
                    onNeverHeard: {
                        searchText = "heard:never"
                        sidebarPage = .library
                    })
            } else {
                ListeningSidebarView(
                    controller: listening,
                    selectedListID: $selectedListeningListID, page: sidebarPage,
                    isLight: isLight, hasCurrentTrack: model.playlist.track(at: model.currentTrackIdx) != nil,
                    onNewList: { prepareListeningList(entries: [], name: "") },
                    onRenameList: prepareListeningRename,
                    onPlayList: startSavedListeningList,
                    onAppendCurrent: model.appendCurrentListeningSubtune,
                    onEditSubtune: prepareListeningSubtune,
                    onPlayQueueEntry: model.selectListeningQueueEntry,
                    onSaveQueue: {
                        prepareListeningList(
                            entries: listening.queue?.items ?? [],
                            name: listening.queue?.displayName ?? CoreLocalization.string("Hörfolge"))
                    },
                    onEndQueue: {
                        model.stopPlayback()
                        listening.setQueue(nil)
                    }
                )
                .disabled(!listening.isLoaded)
            }

            Divider()
                .background(borderCol)

            // Metadata Panel
            VStack(alignment: .leading, spacing: 6) {
                MetaLine(label: CoreLocalization.string("TITEL"), value: coordinator.trackName, theme: theme)
                MetaLine(label: CoreLocalization.string("KOMPONIST"), value: coordinator.composer, theme: theme)
                MetaLine(label: "INFO", value: coordinator.info, theme: theme)
                if let track = model.playlist.track(at: model.currentTrackIdx) {
                    let remembered = listening.isSubtuneFavorite(trackID: track.id, subtune: coordinator.currentSubtune)
                    Button {
                        listening.toggleSubtuneFavorite(trackID: track.id, subtune: coordinator.currentSubtune)
                    } label: {
                        Label(
                            remembered
                                ? CoreLocalization.format("Subtune %@ gemerkt", coordinator.currentSubtune + 1)
                                : CoreLocalization.format("Subtune %@ merken", coordinator.currentSubtune + 1),
                            systemImage: remembered ? "star.fill" : "star")
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundColor(remembered ? (isLight ? .macLightWarning : .yellow) : textSecCol)
                    .help(
                        remembered
                            ? CoreLocalization.string("Diesen Subtune aus den Favoriten entfernen")
                            : CoreLocalization.string("Diesen Subtune in Lieblings-Subtunes aufnehmen")
                    )
                    .accessibilityIdentifier("favorite-current-subtune")
                    .disabled(listening.isReadOnly || !listening.isLoaded)
                }

                // Anmerkungen der HVSC-Kuratoren zum laufenden Titel
                // (STIL). Sie erscheinen nur, wenn es welche gibt —
                // ohne HVSC-Sammlung bleibt der Bereich unsichtbar
                // statt leer herumzustehen.
                if let stil = model.currentSTILInfo {
                    Divider()
                        .background(borderCol)
                        .padding(.vertical, 2)
                    Text("STIL")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(textSecCol)
                    // Eigener Rollbereich mit fester Hoehe: Manche
                    // Kommentare der HVSC sind Absaetze, die sonst die
                    // ganze Seitenleiste auseinanderziehen wuerden.
                    ScrollView {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(Array(stil.orderedFields.enumerated()), id: \.offset) { _, field in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(field.label)
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundColor(textSecCol)
                                    Text(field.value)
                                        .font(.system(size: 11))
                                        .foregroundColor(textCol)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 140)
                }

                if let err = model.errorMessage {
                    Text(err)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.red)
                        .padding(.top, 4)
                }
            }
            .padding(12)
            .background(bgSecondary)
        }
        .frame(width: sidebarLayoutWidth)
        .background(bgSecondary)

        .sheet(isPresented: $showListeningNameSheet) {
            ListeningNameSheet(
                name: $listeningName, renaming: renamingListeningListID != nil,
                onSave: saveListeningListName, onCancel: { showListeningNameSheet = false })
        }
        .sheet(isPresented: $showListeningSubtuneSheet) {
            ListeningSubtuneSheet(
                subtune: $editingListeningSubtune, count: editingListeningSubtuneCount,
                title: editingListeningTitle,
                onSave: {
                    if let listID = editingListeningListID, let entryID = editingListeningEntryID {
                        listening.setSubtune(editingListeningSubtune - 1, entryID: entryID, listID: listID)
                    }
                    showListeningSubtuneSheet = false
                }, onCancel: { showListeningSubtuneSheet = false })
        }
    }

    @ViewBuilder
    private func sidebarTab(_ title: String, symbol: String) -> some View {
        if sidebarLayoutWidth >= 320 {
            Text(title)
        } else {
            Image(systemName: symbol).help(title).accessibilityLabel(title)
        }
    }
    private func openPersonalCollection() {
        if model.preparePersonalCollection() { showCollectionTransfer = true }
    }

    private func startListeningScope(_ scope: ListeningScope, name: String) {
        if model.startListeningScope(scope, name: name) { sidebarPage = .queue }
    }

    private func startSavedListeningList(_ list: SavedListeningList, entryID: UUID?) {
        if model.startSavedListeningList(list, entryID: entryID) { sidebarPage = .queue }
    }

    private func enqueueLibraryTrack(_ index: Int) {
        if model.enqueueLibraryTrack(index) { sidebarPage = .queue }
    }

    private var librarySidebarContent: some View {
        let isLight = theme == .light
        let textCol = isLight ? Color.macLightText : Color.macDarkText
        let textSecCol = isLight ? Color.macLightSecondary : Color.macDarkSecondary
        let accentCol = isLight ? Color.macLightAccent : Color.macDarkAccent
        let borderCol = isLight ? Color.macLightBorder : Color.macDarkBorder
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(CoreLocalization.string("BIBLIOTHEK"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(textSecCol)
                // Solange die Bibliothek gegen das Dateisystem
                // abgeglichen wird, ist die Liste schon benutzbar (sie
                // steht aus dem gespeicherten Index) — aber eben noch
                // nicht vollstaendig. Das sagt dieser Ring.
                if model.isScanningLibrary {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .controlSize(.small)
                        .scaleEffect(0.6)
                        .frame(width: 12, height: 12)
                        .help(CoreLocalization.string("Bibliothek wird abgeglichen …"))
                }
                Spacer()
                // Umschalter zwischen flacher Titelliste und
                // Ordneransicht. Bei einer HVSC-Sammlung ist die flache
                // Liste mit 50.000 Zeilen kaum zu ueberblicken; die
                // Ordner sind dort die eigentliche Gliederung
                // (Komponist, Spiel, Sammlung).
                if !model.playlist.isEmpty {
                    Button(action: { showFolderTree.toggle() }) {
                        Image(
                            systemName: showFolderTree
                                ? "list.bullet.indent"
                                : "list.bullet"
                        )
                        .font(.system(size: 10))
                        .foregroundColor(showFolderTree ? accentCol : textSecCol)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityLabel(CoreLocalization.string("Ordneransicht"))
                    .accessibilityValue(showFolderTree ? CoreLocalization.string("An") : CoreLocalization.string("Aus"))
                    .help(
                        showFolderTree
                            ? CoreLocalization.string("Als flache Liste zeigen")
                            : CoreLocalization.string("Nach Ordnern gliedern"))
                }
                // Alles auf- oder zuklappen — nur in der Ordneransicht
                // und nur, wenn es ueberhaupt Ordner gibt.
                if showFolderTree, !model.folderTree.subfolders.isEmpty {
                    Button(action: model.expandAllFolders) {
                        Image(systemName: "chevron.down.2")
                            .font(.system(size: 9))
                            .foregroundColor(textSecCol)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityLabel(CoreLocalization.string("Alle Ordner aufklappen"))
                    .help(CoreLocalization.string("Alle Ordner aufklappen"))

                    Button(action: model.collapseAllFolders) {
                        Image(systemName: "chevron.up.2")
                            .font(.system(size: 9))
                            .foregroundColor(textSecCol)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityLabel(CoreLocalization.string("Alle Ordner zuklappen"))
                    .help(CoreLocalization.string("Alle Ordner zuklappen"))
                }
                // Filter "nur Favoriten" (Stern) neben dem Papierkorb.
                if !model.playlist.isEmpty {
                    Button(action: { favoritesOnly.toggle() }) {
                        Image(systemName: favoritesOnly ? "star.fill" : "star")
                            .font(.system(size: 10))
                            .foregroundColor(favoritesOnly ? .yellow : textSecCol)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityLabel(CoreLocalization.string("Nur Favoriten zeigen"))
                    .accessibilityValue(favoritesOnly ? CoreLocalization.string("An") : CoreLocalization.string("Aus"))
                    .help(
                        favoritesOnly
                            ? CoreLocalization.string("Alle Titel zeigen")
                            : CoreLocalization.string("Nur Favoriten zeigen"))

                    Button(action: model.clearPlaylist) {
                        Image(systemName: "trash")
                            .font(.system(size: 10))
                            .foregroundColor(textSecCol)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityLabel(CoreLocalization.string("Playlist leeren"))
                    .help(CoreLocalization.string("Playlist leeren"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 6)

            // Live-Suche: filtert die Playlist waehrend des Tippens.
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundColor(textSecCol)
                TextField(CoreLocalization.string("Suchen"), text: $searchText)
                    .focused(isSearchFocused)
                    .accessibilityLabel(CoreLocalization.string("Titel oder Ordner suchen"))
                    .textFieldStyle(PlainTextFieldStyle())
                    .font(.system(size: 12))
                    .foregroundColor(textCol)
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(textSecCol)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .accessibilityLabel(CoreLocalization.string("Suche löschen"))
                    .help(CoreLocalization.string("Suche löschen"))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isLight ? Color.macLightSurface : Color.macDarkSurface)
            .cornerRadius(6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(borderCol, lineWidth: 1))
            .padding(.horizontal, 12)
            .padding(.bottom, 6)

            LibrarySearchTools(
                metadata: metadataIndex, saved: savedSearches, query: $searchText, favoritesOnly: $favoritesOnly,
                isLight: isLight)
            libraryListeningActions

            TrackListView(
                playlist: model.playlist,
                currentTrackIdx: model.currentTrackIdx,
                searchText: searchText,
                metadataRecords: metadataIndex.records,
                database: model.songlengthDB,
                lengthResolver: model.lengthResolver,
                clockMode: coordinator.clockMode,
                computedLength: model.computedLength,
                playbackSettings: playbackOptions.document,
                heardMD5s: history.isLoaded && !history.isReadOnly ? history.document.heardMD5s : nil,
                favoritesOnly: favoritesOnly,
                favorites: model.favorites,
                isLight: isLight,
                showTree: showFolderTree && model.folderTreeReady,
                folderTree: model.folderTree,
                expandedFolders: model.expandedFolders,
                onSelect: { model.selectTrack(at: $0) },
                onToggleFavorite: model.toggleFavorite,
                onToggleFolder: model.toggleFolder,
                onPlayFolder: {
                    startListeningScope(.folder($0), name: $0.isEmpty ? CoreLocalization.string("Sammlung") : $0)
                },
                onSaveFolder: {
                    prepareListeningList(
                        scope: .folder($0), name: $0.isEmpty ? CoreLocalization.string("Sammlung") : $0)
                },
                onQueueNext: enqueueLibraryTrack,
                onSaveSingle: saveSingleListeningTrack,
                listeningLists: listening.activeLists.filter { $0.kind == .regular },
                onAppendToList: model.appendLibraryTrack
            )
            .disabled(!listening.isLoaded)

        }
    }

    private var visibleListeningName: String {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            return favoritesOnly
                ? CoreLocalization.format("Favoriten: %@", query) : CoreLocalization.format("Suche: %@", query)
        }
        return favoritesOnly ? CoreLocalization.string("Favoriten") : CoreLocalization.string("Bibliotheksauswahl")
    }

    private var libraryListeningActions: some View {
        VStack(alignment: .leading, spacing: 5) {
            Menu(CoreLocalization.string("Auswahl")) {
                Button(CoreLocalization.string("Gesamte Bibliothek abspielen")) {
                    startListeningScope(.library, name: CoreLocalization.string("Bibliothek"))
                }
                Button(CoreLocalization.string("Sichtbare Auswahl abspielen")) {
                    startListeningScope(
                        .visible(searchText: searchText, favoritesOnly: favoritesOnly), name: visibleListeningName)
                }
                Button(CoreLocalization.string("Favoriten abspielen")) {
                    startListeningScope(.favorites, name: CoreLocalization.string("Favoriten"))
                }
                Divider()
                Button(CoreLocalization.string("Sichtbare Auswahl als Hörfolge sichern …")) {
                    prepareListeningList(
                        scope: .visible(searchText: searchText, favoritesOnly: favoritesOnly),
                        name: visibleListeningName)
                }
                .disabled(listening.isReadOnly)
                Button(CoreLocalization.string("Favoriten als Hörfolge sichern …")) {
                    prepareListeningList(scope: .favorites, name: CoreLocalization.string("Favoriten"))
                }
                .disabled(listening.isReadOnly)
                if let track = model.playlist.track(at: model.currentTrackIdx) {
                    Divider()
                    Button(CoreLocalization.string("Aktuellen Ordner abspielen")) {
                        startListeningScope(.folder(track.folderPath), name: CoreLocalization.string("Ordner"))
                    }
                }
            }
            .controlSize(.small)
            .accessibilityIdentifier("listening-selection-menu")
            .disabled(model.playlist.isEmpty || !listening.isLoaded)
            if listening.storageError != nil {
                Button(CoreLocalization.string("Hörfolgen: Speicherproblem")) { sidebarPage = .lists }
                    .buttonStyle(.plain)
                    .font(.caption2)
                    .foregroundColor(theme == .light ? .macLightWarning : .orange)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private func prepareListeningList(scope: ListeningScope, name: String) {
        prepareListeningList(
            entries: LibrarySearchSelection.entries(
                in: model.playlist, scope: scope, favorites: model.favorites, records: metadataIndex.records,
                duration: model.knownLibraryDuration, heard: { history.hasHeard(md5: $0.md5) }), name: name)
    }

    private func prepareListeningList(entries: [ListeningEntry], name: String) {
        creatingListeningEntries = entries
        listeningName = name
        renamingListeningListID = nil
        showListeningNameSheet = true
    }

    private func prepareListeningRename(_ list: SavedListeningList) {
        listeningName = list.name
        renamingListeningListID = list.id
        showListeningNameSheet = true
    }

    private func saveListeningListName() {
        guard showListeningNameSheet else { return }
        if let id = renamingListeningListID {
            listening.renameList(id, to: listeningName)
        } else if let id = listening.createList(name: listeningName, entries: creatingListeningEntries) {
            selectedListeningListID = id
        }
        showListeningNameSheet = false
        sidebarPage = .lists
    }

    private func saveSingleListeningTrack(_ index: Int) {
        guard let track = model.playlist.track(at: index) else { return }
        prepareListeningList(entries: [ListeningEntry(trackID: track.id)], name: track.name)
    }

    private func prepareListeningSubtune(_ list: SavedListeningList, entry: ListeningEntry) {
        guard let url = entry.url(relativeTo: model.library?.root, allowExternal: true),
            let data = try? Data(contentsOf: url), let sid = try? SidParser.parse(data: data)
        else {
            model.errorMessage = CoreLocalization.format("Die Subtunes von %@ sind nicht erreichbar.", entry.title)
            return
        }
        editingListeningListID = list.id
        editingListeningEntryID = entry.id
        editingListeningTitle = entry.title
        editingListeningSubtuneCount = sid.subtuneAmount
        editingListeningSubtune = min(sid.subtuneAmount, (entry.subtune ?? 0) + 1)
        showListeningSubtuneSheet = true
    }

}
