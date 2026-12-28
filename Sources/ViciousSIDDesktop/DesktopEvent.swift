import Foundation
import ViciousSIDPlayerCore

enum DesktopEvent: Encodable {
    case ready(settings: DesktopSettings, root: String, profileReadable: Bool)
    case state(DesktopState)
    case library(DesktopLibraryState)
    case error(String)

    private enum Key: String, CodingKey { case event, settings, root, message, profileReadable }

    func encode(to encoder: any Encoder) throws {
        var payload = encoder.container(keyedBy: Key.self)
        switch self {
        case let .ready(settings, root, profileReadable):
            try payload.encode("ready", forKey: .event)
            try payload.encode(settings, forKey: .settings)
            try payload.encode(root, forKey: .root)
            try payload.encode(profileReadable, forKey: .profileReadable)
        case .state(let state):
            try payload.encode("state", forKey: .event)
            try state.encode(to: encoder)
        case .library(let library):
            try payload.encode("library", forKey: .event)
            try library.encode(to: encoder)
        case .error(let message):
            try payload.encode("error", forKey: .event)
            try payload.encode(message, forKey: .message)
        }
    }
}

struct DesktopLibraryState: Encodable {
    enum Row: Encodable {
        case track(
            id: String, name: String, title: String, folder: String, index: Int, depth: Int, favorite: Bool,
            detail: String)
        case folder(id: String, name: String, depth: Int, expanded: Bool, count: Int)

        private enum Key: String, CodingKey {
            case id, name, title, folder, index, depth, favorite, detail, folderRow, expanded, count
        }

        func encode(to encoder: any Encoder) throws {
            var row = encoder.container(keyedBy: Key.self)
            switch self {
            case let .track(id, name, title, folder, index, depth, favorite, detail):
                try row.encode(id, forKey: .id)
                try row.encode(name, forKey: .name)
                try row.encode(title, forKey: .title)
                try row.encode(folder, forKey: .folder)
                try row.encode(index, forKey: .index)
                try row.encode(depth, forKey: .depth)
                try row.encode(favorite, forKey: .favorite)
                try row.encode(detail, forKey: .detail)
            case let .folder(id, name, depth, expanded, count):
                try row.encode(id, forKey: .id)
                try row.encode(name, forKey: .name)
                try row.encode(depth, forKey: .depth)
                try row.encode(true, forKey: .folderRow)
                try row.encode(expanded, forKey: .expanded)
                try row.encode(count, forKey: .count)
            }
        }
    }

    struct Tune: Encodable {
        let index: Int
        let name: String
    }

    let rows: [Row]
    let folders: Bool
    let count: Int
    let visible: Int
    let queryError: String
    let revision: Int
    let tunes: [Tune]
    let saved: SavedLibrarySearchDocument
    let indexing: Bool
    let indexed: Int
    let total: Int
}

// Bei einem Zustandsdelta bedeutet ein fehlender Schlüssel „unverändert“.
// Für Felder, deren Inhalt gelöscht werden kann, muss null auf der Leitung stehen.
@propertyWrapper
struct DesktopNullable<Value: Encodable>: Encodable {
    let wrappedValue: Value?

    init(wrappedValue: Value?) {
        self.wrappedValue = wrappedValue
    }

    func encode(to encoder: any Encoder) throws {
        var field = encoder.singleValueContainer()
        try field.encode(wrappedValue)
    }
}

struct DesktopState: Encodable {
    struct Field: Encodable {
        let label: String
        let value: String
    }

    struct Chip: Encodable {
        struct Voice: Encodable {
            let envelope: Float
            let frequency: Int
            let hertz: Double
            let gate: Int
            let waveform: Int
            let pulsewidth: Float
            let note: String
            let midi: Int
            let cents: Double
        }

        struct Register: Encodable {
            let offset: Int
            let label: String
            let value: Int
        }

        let chip: Int
        let model: Int
        let address: UInt32
        let voices: [Voice]
        let registers: [Register]
    }

    struct Export: Encodable {
        struct Progress: Encodable {
            let fraction: Double
            let fileName: String
            let completed: Int
            let total: Int
        }

        struct Item: Encodable {
            let id: Int
            let title: String
            let duration: String
            let channels: Int
            let activeChips: [Int]
            let filename: String
        }

        let state: String
        let error: String
        let format: String
        let formats: [String]
        let canExport: Bool
        let isUsingSlice: Bool
        @DesktopNullable var progress: Progress?
    }

    struct Collection: Encodable, Equatable {
        struct Conflict: Encodable, Equatable {
            let id: String
            let label: String
            let canUseImported: Bool
            let existing: String
            let imported: String
        }

        struct Issue: Encodable, Equatable {
            let kind: String
            var id: String? = nil
            var category: String? = nil
            var reference: PersonalCollectionReference? = nil
            let detail: String
            let checkable: Bool
            let selected: Bool
        }

        let canApply: Bool
        let busy: Bool
        let error: String
        let completion: String
        let canRepair: Bool
        let areas: [String]
        let auditing: Bool
        let hasReport: Bool
        let skipped: Int
        let summary: String
        let conflicts: [Conflict]
        let issues: [Issue]
    }

    let emptyBufferCount: UInt32?
    let activeLibraryID: String
    let state: String
    let elapsed: Double
    let duration: Double
    let elapsedText: String
    let durationText: String
    let durationSource: String
    let title: String
    let composer: String
    let info: String
    @DesktopNullable var personalReference: ListeningPersonalReference?
    let trackID: String
    let filename: String
    let path: String
    let subtune: Int
    let subtunes: Int
    let volume: Double
    let model: Int
    let clock: String
    let clockLabel: String
    let mixMuted: [Bool]
    let chipMuted: [Bool]
    let solos: [Int]
    let effectiveMuted: [Bool]
    let filter: Bool
    let seeking: Bool
    @DesktopNullable var loopA: Double?
    @DesktopNullable var loopB: Double?
    let loopEnabled: Bool
    let loopPreparing: Bool
    let revision: Int
    let scanning: Bool
    let indexing: Bool
    let indexed: Int
    let total: Int
    let stil: [Field]
    let subtuneFavorite: Bool
    let remainingSleep: Double
    let remainingSleepText: String
    let sleepActive: Bool
    let stopAfter: Bool
    let expired: Bool
    let error: String
    let export: Export
    let chips: [Chip]?
    let listening: ListeningLibraryDocument?
    let history: ListeningHistoryDocument?
    let playback: PlaybackSettingsDocument?
    let exportItems: [Export.Item]?
    let exportSelected: [Int]?
    let collection: Collection?
}
