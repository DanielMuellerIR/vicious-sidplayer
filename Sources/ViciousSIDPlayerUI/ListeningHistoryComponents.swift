import SwiftUI
import ViciousSIDPlayerCore

public struct HistoryEditorTarget: Identifiable {
    public let id = UUID()
    public let reference: ListeningPersonalReference
    public let position: Double?

    public init(reference: ListeningPersonalReference, position: Double? = nil) {
        self.reference = reference
        self.position = position
    }

    public func canSave(_ text: String, readOnly: Bool) -> Bool {
        guard !readOnly else { return false }
        if position == nil { return text.count <= 16_000 }
        return text.count <= 200 && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @MainActor
    public func save(_ text: String, to controller: ListeningHistoryController) {
        if let position {
            controller.saveBookmark(reference: reference, title: text, position: position)
        } else {
            controller.setNote(text, for: reference)
        }
    }
}

public struct HistoryReferenceLabel: View {
    private let reference: ListeningPersonalReference

    public init(_ reference: ListeningPersonalReference) {
        self.reference = reference
    }

    private var title: String {
        if let subtune = reference.subtune {
            return "\(reference.trackID) · Subtune \(subtune + 1)"
        }
        return CoreLocalization.format("%@ · ganze Datei", reference.trackID)
    }

    public var body: some View {
        Text(verbatim: title)
            #if os(macOS)
                .lineLimit(2).help(title)
            #endif
    }
}

public struct HistoryPlaybackControls: View {
    private let reference: ListeningPersonalReference
    private let position: Double
    private let secondary: Color
    private let onPlay: (ListeningPersonalReference, Double) -> Void

    public init(
        reference: ListeningPersonalReference, position: Double, secondary: Color = .secondary,
        onPlay: @escaping (ListeningPersonalReference, Double) -> Void
    ) {
        self.reference = reference
        self.position = position
        self.secondary = secondary
        self.onPlay = onPlay
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            HStack(spacing: buttonSpacing) {
                #if os(macOS)
                    Button {
                        onPlay(reference, 0)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .help(CoreLocalization.string("Von Anfang abspielen")).accessibilityLabel(
                        CoreLocalization.string("Von Anfang abspielen"))
                #else
                    Button(CoreLocalization.string("Von Anfang")) { onPlay(reference, 0) }
                #endif
                Button(CoreLocalization.format("Ab %@", PlaytimeFormat.string(position))) {
                    onPlay(reference, position)
                }
                .disabled(isBeyondLimit)
            }
            #if os(macOS)
                .controlSize(.small)
            #else
                .buttonStyle(.borderless)
            #endif
            if isBeyondLimit {
                Text(CoreLocalization.string("Positionssprünge sind bis 20:00 min möglich."))
                    .font(caption).foregroundStyle(secondary)
            }
        }
    }

    private var isBeyondLimit: Bool { position > ViciousProcessor.maximumSeekSeconds }

    #if os(macOS)
        private let spacing: CGFloat = 4
        private let buttonSpacing: CGFloat? = nil
        private let caption: Font = .caption2
    #else
        private let spacing: CGFloat = 6
        private let buttonSpacing: CGFloat? = 20
        private let caption: Font = .caption
    #endif
}
