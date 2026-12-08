import Foundation

public struct PlaybackTrack {
    public let sid: SidFileData
    public let md5: String
    public let fallbackTitle: String

    public enum LoadError: Error {
        case invalidSubtune
    }

    /// Lädt und validiert den Titel, bevor der Aufrufer die laufende Wiedergabe ersetzt.
    public static func load(from url: URL, subtune: Int = 0) throws -> Self {
        #if os(macOS) || os(iOS)
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        #endif
        let data = try Data(contentsOf: url)
        let sid = try SidParser.parse(data: data)
        guard (0..<sid.subtuneAmount).contains(subtune) else { throw LoadError.invalidSubtune }
        return Self(
            sid: sid, md5: SonglengthDB.md5Hex(of: data),
            fallbackTitle: url.deletingPathExtension().lastPathComponent)
    }
}

public struct PlaybackSessionPosition: Equatable {
    public let trackID: String
    public let subtune: Int
    public let seconds: Double

    public init(trackID: String, subtune: Int, seconds: Double) {
        self.trackID = trackID
        self.subtune = subtune
        self.seconds = seconds
    }

    public var restoreSeconds: Double? { seconds.isFinite && seconds > 1 ? seconds : nil }

    public static func bucket(for seconds: Double) -> Int {
        Int(exactly: (seconds / 5).rounded(.towardZero)) ?? -1
    }
}

/// Verwendet die bestehenden plattformspezifischen Einstellungsschlüssel.
@MainActor
public struct PlaybackSessionStore {
    private let defaults: UserDefaults
    private let trackKey: String
    private let subtuneKey: String
    private let positionKey: String

    public init(defaults: UserDefaults, trackKey: String, subtuneKey: String, positionKey: String) {
        self.defaults = defaults
        self.trackKey = trackKey
        self.subtuneKey = subtuneKey
        self.positionKey = positionKey
    }

    public var position: PlaybackSessionPosition? {
        guard let id = defaults.string(forKey: trackKey), !id.isEmpty else { return nil }
        return PlaybackSessionPosition(
            trackID: id, subtune: defaults.integer(forKey: subtuneKey),
            seconds: defaults.double(forKey: positionKey))
    }

    public func save(_ position: PlaybackSessionPosition) {
        defaults.set(position.trackID, forKey: trackKey)
        defaults.set(position.subtune, forKey: subtuneKey)
        defaults.set(position.seconds, forKey: positionKey)
    }

    public func updateTrackID(_ id: String) {
        defaults.set(id, forKey: trackKey)
    }

    public func clear() {
        for key in [trackKey, subtuneKey, positionKey] { defaults.removeObject(forKey: key) }
    }
}
