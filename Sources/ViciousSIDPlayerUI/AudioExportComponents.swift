import SwiftUI
import ViciousSIDPlayerCore

@MainActor
public enum AudioExportPresentationText {
    public static func size(for controller: AudioExportController, quality: AACExportQuality) -> String {
        guard let bytes = controller.estimatedBytes(quality: quality) else {
            return CoreLocalization.string("FLAC-Größe hängt vom Inhalt ab.")
        }
        let value = bytes.formatted(.byteCount(style: .file).locale(CoreLocalization.locale))
        return controller.format == .m4a ? String(format: CoreLocalization.string("Ca. %@"), value) : value
    }

    public static func phase(for controller: AudioExportController) -> String {
        if controller.state == .preparing { return CoreLocalization.string("Exportvorschau wird vorbereitet …") }
        if controller.state == .cancelling { return CoreLocalization.string("Export wird abgebrochen …") }
        switch controller.progress?.phase {
        case .encoding: return CoreLocalization.string("Audio wird codiert …")
        case .metadata: return CoreLocalization.string("Metadaten werden geschrieben …")
        default: return CoreLocalization.string("Audio wird gerendert …")
        }
    }

    public static func result(for result: AudioExportResult) -> String {
        if result.wasCancelled {
            return CoreLocalization.string("Export abgebrochen; fertige Dateien bleiben erhalten.")
        }
        if result.error != nil { return CoreLocalization.string("Export beendet; fertige Dateien bleiben erhalten.") }
        return CoreLocalization.string("Export abgeschlossen.")
    }
}

public struct AudioExportPreviewRows: View {
    @ObservedObject private var controller: AudioExportController
    private let fileNameLines: Int
    private let rowSpacing: CGFloat

    public init(controller: AudioExportController, fileNameLines: Int, rowSpacing: CGFloat) {
        self.controller = controller
        self.fileNameLines = fileNameLines
        self.rowSpacing = rowSpacing
    }

    public var body: some View {
        LazyVStack(alignment: .leading, spacing: rowSpacing) {
            ForEach(controller.items) { item in
                let selected = controller.selectedIDs.contains(item.id)
                Button {
                    controller.toggleSelection(item.id)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: selected ? "checkmark.square.fill" : "square")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.fileName).lineLimit(fileNameLines).truncationMode(.middle)
                            Text(durationLabel(item)).font(.caption)
                                .foregroundStyle(item.hasValidDuration(for: controller.format) ? Color.secondary : .red)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(
                    selected ? Text(CoreLocalization.string("An")) : Text(CoreLocalization.string("Aus"))
                )
                #if os(macOS)
                    .help(item.fileName)
                #endif
            }
        }
    }

    private func durationLabel(_ item: AudioExportItem) -> String {
        guard item.hasValidDuration else { return CoreLocalization.string("Ungültige Dauer") }
        let source: String
        if controller.isUsingSlice {
            source = CoreLocalization.string("A/B-Ausschnitt")
        } else if item.usesManualDuration {
            source = CoreLocalization.string("Manuelle Dauer")
        } else {
            switch item.durationSource {
            case .personal: source = CoreLocalization.string("Eigene Endzeit")
            case .database: source = "HVSC"
            case .embedded: source = CoreLocalization.string("SID-Datei")
            case .computed: source = CoreLocalization.string("Berechnet")
            case .fallback: source = "Fallback"
            }
        }
        return "\(item.durationDescription) · \(source) · \(item.channels == 2 ? "Stereo" : "Mono")"
    }
}

public enum AudioExportMixChoice: Int, CaseIterable, Identifiable {
    case full, current, channel

    public var id: Self { self }

    @MainActor
    public var label: some View {
        switch self {
        case .full: Text(CoreLocalization.string("Gesamter Mix"))
        case .current: Text(CoreLocalization.string("Aktueller Abhörmix"))
        case .channel: Text(CoreLocalization.string("Einzelner Kanal"))
        }
    }

    public func configuration(for mix: AnalysisMix, channel: Int) -> AudioExportMix {
        switch self {
        case .full: .full
        case .current: .current(mix)
        case .channel: .channel(channel)
        }
    }
}
