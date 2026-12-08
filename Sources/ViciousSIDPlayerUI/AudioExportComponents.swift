import SwiftUI
import ViciousSIDPlayerCore

@MainActor
public enum AudioExportPresentationText {
    public static func size(for controller: AudioExportController, quality: AACExportQuality) -> String {
        guard let bytes = controller.estimatedBytes(quality: quality) else {
            return String(localized: "FLAC-Größe hängt vom Inhalt ab.")
        }
        let value = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return controller.format == .m4a ? String(format: String(localized: "Ca. %@"), value) : value
    }

    public static func phase(for controller: AudioExportController) -> String {
        if controller.state == .preparing { return String(localized: "Exportvorschau wird vorbereitet …") }
        if controller.state == .cancelling { return String(localized: "Export wird abgebrochen …") }
        switch controller.progress?.phase {
        case .encoding: return String(localized: "Audio wird codiert …")
        case .metadata: return String(localized: "Metadaten werden geschrieben …")
        default: return String(localized: "Audio wird gerendert …")
        }
    }

    public static func result(for result: AudioExportResult) -> String {
        if result.wasCancelled { return String(localized: "Export abgebrochen; fertige Dateien bleiben erhalten.") }
        if result.error != nil { return String(localized: "Export beendet; fertige Dateien bleiben erhalten.") }
        return String(localized: "Export abgeschlossen.")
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
                .accessibilityValue(selected ? Text("An") : Text("Aus"))
                #if os(macOS)
                    .help(item.fileName)
                #endif
            }
        }
    }

    private func durationLabel(_ item: AudioExportItem) -> String {
        guard item.hasValidDuration else { return String(localized: "Ungültige Dauer") }
        let source: String
        if controller.isUsingSlice {
            source = String(localized: "A/B-Ausschnitt")
        } else if item.usesManualDuration {
            source = String(localized: "Manuelle Dauer")
        } else {
            switch item.durationSource {
            case .personal: source = String(localized: "Eigene Endzeit")
            case .database: source = "HVSC"
            case .embedded: source = String(localized: "SID-Datei")
            case .computed: source = String(localized: "Berechnet")
            case .fallback: source = String(localized: "Fallback")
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
        case .full: Text("Gesamter Mix")
        case .current: Text("Aktueller Abhörmix")
        case .channel: Text("Einzelner Kanal")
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
