import Foundation
import ViciousSIDPlayerCore

enum DesktopPersonalTarget {
    case current
    case explicit(ListeningPersonalReference?)

    func resolve(current: ListeningPersonalReference?) -> ListeningPersonalReference? {
        switch self {
        case .current: return current
        case .explicit(let reference): return reference
        }
    }
}

enum DesktopCommand: Decodable {
    case remote(url: String)
    case snapshot(includeVisuals: Bool)
    case library(query: String, favoritesOnly: Bool)
    case open(paths: [String])
    case select(index: Int)
    case play
    case pause
    case toggle
    case stop
    case next
    case previous
    case mediaNavigate(previous: Bool)
    case subtune(subtune: Int)
    case seek(seconds: Double)
    case volume(volume: Double)
    case model(model: Int)
    case clock(mode: String)
    case mute(channel: Int)
    case chipMute(chip: Int)
    case solo(channel: Int)
    case clearSolos
    case filter
    case loopA
    case loopB
    case loopToggle
    case loopClear
    case favorite(id: String)
    case subtuneFavorite
    case folders
    case expand(id: String)
    case expandAll
    case collapseAll
    case clear
    case settings(settings: DesktopSettings)
    case rescan
    case repeatMode(mode: String)
    case fade(seconds: Double)
    case endTime(target: DesktopPersonalTarget, title: String, value: String)
    case sleep(minutes: Int)
    case sleepCancel
    case stopAfter
    case queueScope(name: String)
    case queueSelection
    case createList(name: String, trackID: String?, empty: Bool)
    case saveQueue(name: String)
    case listMove(id: UUID?, listID: UUID?, offset: Int)
    case listRemove(id: UUID?, listID: UUID?)
    case listSubtune(id: UUID?, listID: UUID?, subtune: Int?)
    case enqueueNext(trackID: String?)
    case appendTrack(id: UUID?, trackID: String)
    case renameList(id: UUID?, name: String)
    case deleteList(id: UUID?)
    case appendCurrent(id: UUID?)
    case playList(id: UUID?, entryID: UUID?)
    case queuePlay(id: UUID?)
    case queueMove(id: UUID?, offset: Int)
    case queueRemove(id: UUID?)
    case queueEnd
    case bookmark(target: DesktopPersonalTarget, name: String, position: Double?)
    case note(text: String, file: Bool)
    case noteReference(reference: ListeningPersonalReference?, text: String)
    case removeBookmark(id: UUID?)
    case clearHistory
    case playReference(reference: ListeningPersonalReference?, position: Double)
    case saveSearch(name: String)
    case renameSearch(id: UUID?, name: String)
    case deleteSearch(id: UUID?)
    case exportPrepare(scope: String)
    case exportSelect(id: Int)
    case exportDuration(value: String)
    case exportSlice
    case exportFormat(String)
    case export(directory: String, mix: String = "current", channel: Int = 0, quality: Int = 192000)
    case exportCancel
    case collectionReset
    case collectionArea(area: String, enabled: Bool)
    case collectionExport(path: String)
    case collectionImport(path: String)
    case collectionChoice(choice: String, id: String)
    case collectionSkipped(enabled: Bool)
    case collectionApply
    case collectionAcceptPath(reference: PersonalCollectionReference?, enabled: Bool)
    case audit
    case auditExport(String)
    case auditCancel
    case auditSelect(id: String, enabled: Bool)
    case auditRepair
    case quit

    private enum Key: String, CodingKey {
        case area, channel, chip, directory, empty, enabled, entryID, favoritesOnly, file
        case id, index, listID, minutes, name, offset, op, path, paths
        case position, query, reference, scope, seconds, subtune, text, title, trackID
        case url, value, values, visuals, mix, quality
    }

    var changesPlaybackIntent: Bool {
        switch self {
        case .play, .pause, .toggle, .stop, .next, .previous, .mediaNavigate, .seek, .subtune,
            .clear, .open, .select, .queueScope, .queueSelection, .playList, .queuePlay, .queueEnd, .playReference,
            .quit:
            return true
        default: return false
        }
    }

    func suppressesStartupAutoplay(isPlaying: Bool) -> Bool {
        switch self {
        case .pause, .stop, .seek, .clear, .open: return true
        case .toggle: return isPlaying
        default: return false
        }
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        let operation = try values.decode(String.self, forKey: .op)

        func target() -> DesktopPersonalTarget {
            guard values.contains(.reference) else { return .current }
            // Ältere Oberflächen senden für ein leeres Ziel auch ein leeres Objekt.
            return .explicit(try? values.decode(ListeningPersonalReference.self, forKey: .reference))
        }

        func identifier(_ key: Key) throws -> UUID? {
            try values.decodeIfPresent(String.self, forKey: key).flatMap(UUID.init(uuidString:))
        }

        switch operation {
        case "remote":
            self = .remote(url: try values.decodeIfPresent(String.self, forKey: .url) ?? "")
        case "snapshot":
            self = .snapshot(includeVisuals: try values.decodeIfPresent(Bool.self, forKey: .visuals) ?? true)
        case "library":
            self = .library(
                query: try values.decodeIfPresent(String.self, forKey: .query) ?? "",
                favoritesOnly: try values.decodeIfPresent(Bool.self, forKey: .favoritesOnly) ?? false)
        case "open":
            self = .open(paths: try values.decodeIfPresent([String].self, forKey: .paths) ?? [])
        case "select":
            self = .select(index: try values.decodeIfPresent(Int.self, forKey: .index) ?? 0)
        case "play": self = .play
        case "pause": self = .pause
        case "toggle": self = .toggle
        case "stop": self = .stop
        case "next": self = .next
        case "previous": self = .previous
        case "mediaNext": self = .mediaNavigate(previous: false)
        case "mediaPrevious": self = .mediaNavigate(previous: true)
        case "subtune":
            self = .subtune(subtune: try values.decodeIfPresent(Int.self, forKey: .value) ?? 0)
        case "seek":
            self = .seek(seconds: try values.decodeIfPresent(Double.self, forKey: .seconds) ?? 0)
        case "volume":
            self = .volume(volume: try values.decodeIfPresent(Double.self, forKey: .value) ?? 0)
        case "model":
            self = .model(model: try values.decodeIfPresent(Int.self, forKey: .value) ?? 0)
        case "clock":
            self = .clock(mode: try values.decodeIfPresent(String.self, forKey: .value) ?? "")
        case "mute":
            self = .mute(channel: try values.decodeIfPresent(Int.self, forKey: .channel) ?? 0)
        case "chipMute":
            self = .chipMute(chip: try values.decodeIfPresent(Int.self, forKey: .chip) ?? 0)
        case "solo":
            self = .solo(channel: try values.decodeIfPresent(Int.self, forKey: .channel) ?? 0)
        case "clearSolos": self = .clearSolos
        case "filter": self = .filter
        case "loopA": self = .loopA
        case "loopB": self = .loopB
        case "loopToggle": self = .loopToggle
        case "loopClear": self = .loopClear
        case "favorite":
            self = .favorite(id: try values.decodeIfPresent(String.self, forKey: .id) ?? "")
        case "subtuneFavorite": self = .subtuneFavorite
        case "folders": self = .folders
        case "expand":
            self = .expand(id: try values.decodeIfPresent(String.self, forKey: .id) ?? "")
        case "expandAll": self = .expandAll
        case "collapseAll": self = .collapseAll
        case "clear": self = .clear
        case "settings":
            self = .settings(settings: try values.decodeIfPresent(DesktopSettings.self, forKey: .values) ?? [:])
        case "rescan": self = .rescan
        case "repeat":
            self = .repeatMode(mode: try values.decodeIfPresent(String.self, forKey: .value) ?? "")
        case "fade":
            self = .fade(seconds: try values.decodeIfPresent(Double.self, forKey: .value) ?? 0)
        case "endTime":
            self = .endTime(
                target: target(),
                title: try values.decodeIfPresent(String.self, forKey: .title) ?? "",
                value: try values.decodeIfPresent(String.self, forKey: .value) ?? "")
        case "sleep":
            self = .sleep(minutes: try values.decodeIfPresent(Int.self, forKey: .minutes) ?? 0)
        case "sleepCancel": self = .sleepCancel
        case "stopAfter": self = .stopAfter
        case "queueScope":
            self = .queueScope(name: try values.decodeIfPresent(String.self, forKey: .scope) ?? "")
        case "queueSelection": self = .queueSelection
        case "createList":
            self = .createList(
                name: try values.decodeIfPresent(String.self, forKey: .name) ?? "",
                trackID: try values.decodeIfPresent(String.self, forKey: .trackID),
                empty: try values.decodeIfPresent(Bool.self, forKey: .empty) ?? false)
        case "saveQueue":
            self = .saveQueue(name: try values.decodeIfPresent(String.self, forKey: .name) ?? "")
        case "listMove":
            self = .listMove(
                id: try identifier(.id),
                listID: try identifier(.listID),
                offset: try values.decodeIfPresent(Int.self, forKey: .offset) ?? 0)
        case "listRemove":
            self = .listRemove(
                id: try identifier(.id),
                listID: try identifier(.listID))
        case "listSubtune":
            self = .listSubtune(
                id: try identifier(.id),
                listID: try identifier(.listID),
                subtune: try values.decodeIfPresent(Int.self, forKey: .value))
        case "enqueueNext":
            self = .enqueueNext(trackID: try values.decodeIfPresent(String.self, forKey: .trackID))
        case "appendTrack":
            self = .appendTrack(
                id: try identifier(.id),
                trackID: try values.decodeIfPresent(String.self, forKey: .trackID) ?? "")
        case "renameList":
            self = .renameList(
                id: try identifier(.id),
                name: try values.decodeIfPresent(String.self, forKey: .name) ?? "")
        case "deleteList":
            self = .deleteList(id: try identifier(.id))
        case "appendCurrent":
            self = .appendCurrent(id: try identifier(.id))
        case "playList":
            self = .playList(
                id: try identifier(.id),
                entryID: try identifier(.entryID))
        case "queuePlay":
            self = .queuePlay(id: try identifier(.id))
        case "queueMove":
            self = .queueMove(
                id: try identifier(.id),
                offset: try values.decodeIfPresent(Int.self, forKey: .offset) ?? 0)
        case "queueRemove":
            self = .queueRemove(id: try identifier(.id))
        case "queueEnd": self = .queueEnd
        case "bookmark":
            self = .bookmark(
                target: target(),
                name: try values.decodeIfPresent(String.self, forKey: .name) ?? "",
                position: try values.decodeIfPresent(Double.self, forKey: .position))
        case "note":
            self = .note(
                text: try values.decodeIfPresent(String.self, forKey: .text) ?? "",
                file: try values.decodeIfPresent(Bool.self, forKey: .file) ?? false)
        case "noteReference":
            self = .noteReference(
                reference: try values.decodeIfPresent(ListeningPersonalReference.self, forKey: .reference),
                text: try values.decodeIfPresent(String.self, forKey: .text) ?? "")
        case "removeBookmark":
            self = .removeBookmark(id: try identifier(.id))
        case "clearHistory": self = .clearHistory
        case "playReference":
            self = .playReference(
                reference: try values.decodeIfPresent(ListeningPersonalReference.self, forKey: .reference),
                position: try values.decodeIfPresent(Double.self, forKey: .position) ?? 0)
        case "saveSearch":
            self = .saveSearch(name: try values.decodeIfPresent(String.self, forKey: .name) ?? "")
        case "renameSearch":
            self = .renameSearch(
                id: try identifier(.id),
                name: try values.decodeIfPresent(String.self, forKey: .name) ?? "")
        case "deleteSearch":
            self = .deleteSearch(id: try identifier(.id))
        case "exportPrepare":
            self = .exportPrepare(scope: try values.decodeIfPresent(String.self, forKey: .scope) ?? "")
        case "exportSelect":
            self = .exportSelect(id: try values.decodeIfPresent(Int.self, forKey: .id) ?? 0)
        case "exportDuration":
            self = .exportDuration(value: try values.decodeIfPresent(String.self, forKey: .value) ?? "")
        case "exportSlice": self = .exportSlice
        case "exportFormat": self = .exportFormat(try values.decode(String.self, forKey: .value))
        case "export":
            self = .export(
                directory: try values.decode(String.self, forKey: .directory),
                mix: try values.decodeIfPresent(String.self, forKey: .mix) ?? "current",
                channel: try values.decodeIfPresent(Int.self, forKey: .channel) ?? 0,
                quality: try values.decodeIfPresent(Int.self, forKey: .quality) ?? 192000)
        case "exportCancel": self = .exportCancel
        case "collectionReset": self = .collectionReset
        case "collectionArea":
            self = .collectionArea(
                area: try values.decodeIfPresent(String.self, forKey: .area) ?? "",
                enabled: try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? false)
        case "collectionExport":
            self = .collectionExport(path: try values.decodeIfPresent(String.self, forKey: .path) ?? "")
        case "collectionImport":
            self = .collectionImport(path: try values.decodeIfPresent(String.self, forKey: .path) ?? "")
        case "collectionChoice":
            self = .collectionChoice(
                choice: try values.decodeIfPresent(String.self, forKey: .value) ?? "",
                id: try values.decodeIfPresent(String.self, forKey: .id) ?? "")
        case "collectionSkipped":
            self = .collectionSkipped(enabled: try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? false)
        case "collectionApply": self = .collectionApply
        case "collectionAcceptPath":
            self = .collectionAcceptPath(
                reference: try values.decodeIfPresent(PersonalCollectionReference.self, forKey: .reference),
                enabled: try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? false)
        case "audit": self = .audit
        case "auditExport": self = .auditExport(try values.decode(String.self, forKey: .path))
        case "auditCancel": self = .auditCancel
        case "auditSelect":
            self = .auditSelect(
                id: try values.decodeIfPresent(String.self, forKey: .id) ?? "",
                enabled: try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? false)
        case "auditRepair": self = .auditRepair
        case "quit": self = .quit
        default: throw CocoaError(.featureUnsupported)
        }
    }
}
