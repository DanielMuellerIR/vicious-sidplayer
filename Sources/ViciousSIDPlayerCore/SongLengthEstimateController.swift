import Foundation

@MainActor
public final class SongLengthEstimateController {
    private let resolver: SongLengthResolver
    private let estimate: @Sendable (SongLengthResolver, SongLengthEstimateTicket) async throws -> Double?
    private var owner: SongLengthEstimateTicket?
    public private(set) var runningTask: Task<Void, Never>?

    public init(
        resolver: SongLengthResolver,
        estimate: @escaping @Sendable (SongLengthResolver, SongLengthEstimateTicket) async throws -> Double? = {
            try $0.runEstimate(ticket: $1)
        }
    ) {
        self.resolver = resolver
        self.estimate = estimate
    }

    deinit {
        runningTask?.cancel()
        if let owner { resolver.fail(ticket: owner) }
    }

    /// Der Resolver entwertet veraltete Cache-Schreiber. Der Controller hält
    /// den Task zur Stornierung und für das Zurücksetzen der Bibliothek.
    public func resolve(
        md5: String?, subtune: Int, databaseLengths: [Double]?, fileURL: URL?,
        clockMode: SidClockMode, personalDuration: Double?, embeddedLengths: [Double]?,
        currentTrack: @escaping @MainActor () -> (md5: String?, subtune: Int),
        update: @escaping @MainActor (Double?) -> Void
    ) {
        let plan = resolver.plan(
            md5: md5, subtune: subtune, databaseLengths: databaseLengths,
            fileURL: fileURL, clockMode: clockMode,
            personalDuration: personalDuration, embeddedLengths: embeddedLengths)
        switch plan {
        case .databaseProvidesLength, .personalProvidesLength, .embeddedProvidesLength, .noLengthKnown:
            cancelTask()
            update(nil)
        case .cached(let seconds):
            cancelTask()
            update(seconds)
        case .estimate(let ticket):
            cancelTask()
            owner = ticket
            update(nil)
            runningTask = Task { [weak self, resolver, estimate] in
                do {
                    let result = try await withThrowingTaskGroup(of: Double?.self) { group in
                        group.addTask(priority: .utility) { try await estimate(resolver, ticket) }
                        return try await group.next() ?? nil
                    }
                    guard let self, owner == ticket else { return }
                    let current = currentTrack()
                    let seconds = resolver.accept(
                        result, ticket: ticket, currentMD5: current.md5,
                        currentSubtune: current.subtune)
                    releaseTask()
                    if let seconds { update(seconds) }
                } catch {
                    guard let self, owner == ticket else { return }
                    resolver.fail(ticket: ticket)
                    releaseTask()
                }
            }
        case .trackNotReady, .alreadyRunning:
            break
        }
    }

    public func cancel() {
        resolver.cancel()
        cancelTask()
    }

    private func cancelTask() {
        runningTask?.cancel()
        releaseTask()
    }

    private func releaseTask() {
        runningTask = nil
        owner = nil
    }
}
