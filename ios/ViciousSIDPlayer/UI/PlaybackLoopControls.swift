import SwiftUI
import ViciousSIDPlayerCore

struct PlaybackLoopControls: View {
    @ObservedObject var coordinator: ViciousCoordinator
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private func time(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(2)).locale(AppLocalization.locale)) + " s" } ?? "—"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            controlsLayout {
                Button {
                    coordinator.setLoopStart()
                } label: {
                    Text("Startpunkt").lineLimit(1).frame(minHeight: 44)
                }
                .accessibilityIdentifier("loop-set-a").disabled(!coordinator.hasSID)
                Button {
                    coordinator.setLoopEnd()
                } label: {
                    Text("Endpunkt").lineLimit(1).frame(minHeight: 44)
                }
                .disabled(coordinator.playbackLoop.start == nil)
                .accessibilityIdentifier("loop-set-b")
            }
            HStack {
                Button {
                    coordinator.setLoopEnabled(!coordinator.playbackLoop.isEnabled)
                } label: {
                    Label(
                        "Wiederholen",
                        systemImage: coordinator.playbackLoop.isEnabled ? "repeat.circle.fill" : "repeat.circle"
                    )
                    .font(.footnote).frame(minWidth: 44, minHeight: 44)
                }
                .tint(coordinator.playbackLoop.isEnabled ? .accentColor : .secondary)
                .disabled(coordinator.playbackLoop.range == nil)
                .accessibilityIdentifier("loop-enabled")
                .accessibilityLabel("Abschnitt wiederholen")
                .accessibilityValue(coordinator.playbackLoop.isEnabled ? Text("An") : Text("Aus"))
                Spacer(minLength: 0)
                Button {
                    coordinator.clearLoop()
                } label: {
                    Image(systemName: "xmark.circle").frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Abschnitt löschen")
            }
            .buttonStyle(.bordered)
            Text("Start \(time(coordinator.playbackLoop.start)) · Ende \(time(coordinator.playbackLoop.end))")
                .font(.caption.monospaced()).foregroundStyle(.secondary)
            Text(
                "Start und Ende markieren einen Abschnitt zum Wiederholen, mindestens 0,25 s. Ein Sprung außerhalb beendet die Schleife."
            )
            .font(.caption2).foregroundStyle(.secondary)
            if coordinator.isPreparingLoop { Text("Schleife wird vorbereitet …").font(.caption) }
            if let error = coordinator.loopError { Text(error).font(.caption).foregroundStyle(.red) }
        }
    }

    private var controlsLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
    }
}
