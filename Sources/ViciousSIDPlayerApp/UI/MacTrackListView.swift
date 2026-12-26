import SwiftUI
import ViciousSIDPlayerCore

// Die Titelliste der Seitenleiste.
//
// Sie ist aus zwei Gruenden eine EIGENE Ansicht und kennt den Koordinator
// bewusst nicht:
//
//  1. Der Koordinator schickt 50-mal je Sekunde neue Anzeigewerte (Huellkurven,
//     Frequenzen, Spielzeit). Stuende die Liste weiter im Rumpf von `MainView`,
//     baute SwiftUI sie in diesem Takt mit auf. Bei 50.000 Titeln lief dabei ein
//     Prozessorkern voll. Eine Equatable-Abkuerzung
//     waere hier jedoch keine sichere Abkuerzung (siehe unten).
//  2. `LazyVStack` statt `VStack`: Ein VStack baut jede Zeile sofort auf, auch
//     die 49.000, die niemand sieht. Bei 50.001 Titeln sprengte das den
//     Ansichtsaufbau von SwiftUI, und die App brach beim Start mit "abort()"
//     ab — am 2026-08-23 dreimal reproduziert. Gemessen wurde am selben Tag
//     auch die Alternative `List` (auf macOS eine NSTableView): Sie stuerzt
//     zwar nicht ab, legt die Zeilen aber trotzdem alle an — 804 MB gegen
//     362 MB beim LazyVStack, bei rund 20 Prozentpunkten mehr Prozessorlast.
//
// Die Auswahl arbeitet weiter mit Positionen in der VOLLEN Liste: Suche und
// Favoritenfilter aendern die laufende Hoerfolge nicht.
struct TrackListView: View {
    let playlist: Playlist
    let currentTrackIdx: Int
    let searchText: String
    let metadataRecords: [String: LibraryMetadataRecord]
    let database: SonglengthDB?
    let lengthResolver: SongLengthResolver
    let clockMode: SidClockMode
    // Eine neue Schaetzung aendert den Resolver-Cache, dessen Instanz gleich
    // bleibt. Dieser Wert zieht die Dauerfilter nach dem Ergebnis nach.
    let computedLength: Double?
    let playbackSettings: PlaybackSettingsDocument
    let heardMD5s: Set<String>?
    let favoritesOnly: Bool
    let favorites: PlaylistFavorites
    let isLight: Bool
    /// Ordneransicht statt flacher Liste.
    let showTree: Bool
    /// Der Ordnerbaum der Bibliothek. Wird nur in der Ordneransicht gebraucht
    /// und aendert sich nur mit dem Bibliotheks-Abgleich.
    let folderTree: MusicLibraryFolder
    /// Pfade der aufgeklappten Ordner.
    let expandedFolders: Set<String>
    let onSelect: (Int) -> Void
    let onToggleFavorite: (Int) -> Void
    let onToggleFolder: (String) -> Void
    let onPlayFolder: (String) -> Void
    let onSaveFolder: (String) -> Void
    let onQueueNext: (Int) -> Void
    let onSaveSingle: (Int) -> Void
    let listeningLists: [SavedListeningList]
    let onAppendToList: (Int, UUID) -> Void

    // Bewusst NICHT `Equatable` mit `.equatable()`: Der Versuch, den Neuaufbau
    // der Liste damit zu ueberspringen, hat die Seitenleiste zeitweise leer
    // stehen lassen — SwiftUI zeigte den alten, noch leeren Stand weiter
    // (2026-08-23). Gemessen hat die Abkuerzung ohnehin nichts gebracht: mit
    // und ohne sie liegt die App bei 50.001 Titeln gleichauf, auch mit ganz
    // aufgeklapptem Baum (386 MB, rund 50 Prozent Prozessorlast — das ist die
    // Grundlast der Emulation).

    private var visibleIndices: [Int] {
        LibrarySearchSelection.indices(
            in: playlist, query: LibrarySearchQuery(searchText), records: metadataRecords,
            favoritesOnly: favoritesOnly, favorites: favorites,
            duration: {
                lengthResolver.knownDuration(
                    md5: $0.md5, subtune: 0, databaseLengths: database?.lengths(forMD5: $0.md5), clockMode: clockMode,
                    personalDuration: playbackSettings.endTime(md5: $0.md5, subtune: 0),
                    embeddedLengths: $0.embeddedSongLengths)
            }, heard: { metadata in heardMD5s.map { $0.contains(metadata.md5) } })
    }

    /// Die Ordneransicht gilt nur fuer die ungefilterte Bibliothek. Sobald
    /// gesucht oder auf Favoriten eingeschraenkt wird, ist die flache Liste die
    /// richtige Antwort: Der Nutzer will die Treffer sehen, nicht die Ordner,
    /// in denen sie liegen.
    private var showsTreeNow: Bool {
        showTree && searchText.trimmingCharacters(in: .whitespaces).isEmpty && !favoritesOnly
    }

    var body: some View {
        let textCol = isLight ? Color.macLightText : Color.macDarkText
        let textSecCol = isLight ? Color.macLightSecondary : Color.macDarkSecondary
        let accentCol = isLight ? Color.macLightAccent : Color.macDarkAccent
        let surfaceCol = isLight ? Color.macLightSurface : Color.macDarkSurface

        let visible = showsTreeNow ? [] : visibleIndices
        ScrollView {
            LazyVStack(spacing: 2) {
                if showsTreeNow {
                    // Position in der Playlist je Titel-ID. Einmal je
                    // Neuaufbau der Ansicht gebaut: Die Playlist einzeln zu
                    // durchsuchen waere bei 50.000 Titeln je Zeile ein
                    // Durchlauf durch die ganze Liste.
                    let indexByID = Dictionary(
                        playlist.tracks.enumerated().map { ($1.id, $0) },
                        uniquingKeysWith: { first, _ in first })
                    ForEach(LibraryOutline.rows(of: folderTree, expanded: expandedFolders)) { item in
                        outlineRow(
                            item,
                            indexByID: indexByID,
                            textCol: textCol,
                            textSecCol: textSecCol,
                            accentCol: accentCol)
                    }
                    if !playlist.externalIndices.isEmpty {
                        Text(CoreLocalization.string("GEÖFFNETE DATEIEN"))
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(textSecCol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                        ForEach(playlist.externalIndices, id: \.self) { idx in
                            row(idx, textCol: textCol, textSecCol: textSecCol, accentCol: accentCol)
                        }
                    }
                } else {
                    if visible.isEmpty {
                        Text(CoreLocalization.string("Keine Treffer.")).font(.caption).foregroundColor(textSecCol)
                            .padding(12)
                    }
                    ForEach(visible, id: \.self) { idx in
                        row(idx, textCol: textCol, textSecCol: textSecCol, accentCol: accentCol)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .background(surfaceCol)
    }

    // Eine Zeile der Ordneransicht: Ordner zum Auf- und Zuklappen, oder ein
    // Titel — dann dieselbe Zeile wie in der flachen Liste, nur eingerueckt.
    @ViewBuilder
    private func outlineRow(
        _ item: LibraryOutlineItem,
        indexByID: [String: Int],
        textCol: Color,
        textSecCol: Color,
        accentCol: Color
    ) -> some View {
        switch item {
        case .folder(let folder):
            Button(action: { onToggleFolder(folder.path) }) {
                HStack(spacing: 6) {
                    Image(systemName: folder.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 10)
                    Image(systemName: "folder")
                        .font(.system(size: 11))
                    Text(folder.name)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    Spacer()
                    Text("\(folder.trackCount)")
                        .font(.system(size: 10))
                        .foregroundColor(textSecCol)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            .foregroundColor(textCol)
            .padding(.leading, CGFloat(folder.depth) * 12)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .help(folder.path)
            .contextMenu {
                Button(CoreLocalization.string("Ordner abspielen")) { onPlayFolder(folder.path) }
                Button(CoreLocalization.string("Ordner als Hörfolge sichern …")) { onSaveFolder(folder.path) }
            }

        case .track(let track):
            // Ein Titel, den die Playlist (noch) nicht kennt, wird nicht
            // gezeigt: Anklicken koennte man ihn ohnehin nicht.
            if let idx = indexByID[track.relativePath] {
                row(idx, textCol: textCol, textSecCol: textSecCol, accentCol: accentCol)
                    .padding(.leading, CGFloat(track.depth) * 12)
            }
        }
    }

    private func metadataHelp(for track: PlaylistTrack) -> String {
        let path = track.folderPath.isEmpty ? track.name : "\(track.folderPath)/\(track.name)"
        guard let metadata = metadataRecords[track.id]?.metadata else {
            return path + CoreLocalization.string("\nMetadaten unbekannt")
        }
        let seconds = lengthResolver.knownDuration(
            md5: metadata.md5, subtune: 0,
            databaseLengths: database?.lengths(forMD5: metadata.md5), clockMode: clockMode,
            personalDuration: playbackSettings.endTime(md5: metadata.md5, subtune: 0),
            embeddedLengths: metadata.embeddedSongLengths)
        let duration = LibraryMetadata.durationDescription(seconds)
        return
            CoreLocalization.format(
                "%@\n%@\n%@\n%@ SID · %@\nDauer von Subtune 1: %@", path,
                metadata.author ?? CoreLocalization.string("Autor unbekannt"),
                metadata.released ?? CoreLocalization.string("Veröffentlichung unbekannt"), metadata.chipCount,
                metadata.modelDescription, duration)
    }

    // Zeile = Auswahl-Button + separater Stern-Button (Favorit an/aus), beide
    // auf gemeinsamem Hintergrund.
    @ViewBuilder
    private func row(
        _ idx: Int,
        textCol: Color,
        textSecCol: Color,
        accentCol: Color
    ) -> some View {
        if let track = playlist.track(at: idx) {
            let isActive = idx == currentTrackIdx
            let isFavorite = favorites.contains(track.id)

            HStack(spacing: 4) {
                Button(action: { onSelect(idx) }) {
                    HStack(spacing: 8) {
                        Image(systemName: isActive ? "play.circle.fill" : "music.note")
                            .font(.system(size: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(metadataRecords[track.id]?.metadata?.title ?? track.name)
                                .font(.system(size: 13)).lineLimit(1)
                            Text(
                                track.name + " · "
                                    + (metadataRecords[track.id]?.metadata?.author
                                        ?? CoreLocalization.string("Autor unbekannt"))
                            )
                            .font(.system(size: 10)).lineLimit(1)
                            .foregroundColor(isActive ? .white : textSecCol)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PlainButtonStyle())
                .help(metadataHelp(for: track))

                Button(action: { onToggleFavorite(idx) }) {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.system(size: 10))
                        .foregroundColor(
                            isFavorite
                                ? .yellow
                                : (isActive ? .white : textSecCol.opacity(0.45)))
                }
                .buttonStyle(PlainButtonStyle())
                .help(
                    isFavorite
                        ? CoreLocalization.string("Favorit entfernen")
                        : CoreLocalization.string("Als Favorit markieren"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isActive ? accentCol : Color.clear)
            .foregroundColor(isActive ? .white : textCol)
            .cornerRadius(6)
            .contextMenu {
                Button(CoreLocalization.string("Als Nächstes")) { onQueueNext(idx) }
                Menu(CoreLocalization.string("Zu Hörfolge hinzufügen")) {
                    if listeningLists.isEmpty { Text(CoreLocalization.string("Noch keine Hörfolgen")) }
                    ForEach(listeningLists) { list in
                        Button(list.displayName) { onAppendToList(idx, list.id) }
                    }
                }
                Button(CoreLocalization.string("Neue Hörfolge mit diesem Titel …")) { onSaveSingle(idx) }
            }
        }
    }
}

/// Reicht das AppKit-Fenster nach oben, in dem diese Ansicht haengt.
///
/// Gebraucht wird das, weil SwiftUI die Fenstergroesse nicht selbst umstellen
/// kann: Der Wechsel in den Mini-Player zieht das Fenster zusammen. Das Fenster
/// zu ERRATEN (etwa `NSApp.windows.first`) waere bruechig — Einstellungen und
/// Panels sind auch Fenster.
