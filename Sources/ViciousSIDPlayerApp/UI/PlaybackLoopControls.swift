import SwiftUI
import ViciousSIDPlayerCore

struct PlaybackLoopControls: View {
    @ObservedObject var coordinator: ViciousCoordinator
    private func time(_ value: Double?) -> String {
        value.map { String(format: "%.2f s", locale: CoreLocalization.locale, $0) } ?? "—"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button(CoreLocalization.string("A setzen")) { coordinator.setLoopStart() }
                    .accessibilityIdentifier("loop-set-a").disabled(!coordinator.hasSID)
                Button(CoreLocalization.string("B setzen")) { coordinator.setLoopEnd() }
                    .disabled(coordinator.playbackLoop.start == nil)
                    .accessibilityIdentifier("loop-set-b")
                Toggle(
                    "A/B",
                    isOn: Binding(
                        get: { coordinator.playbackLoop.isEnabled },
                        set: { coordinator.setLoopEnabled($0) })
                )
                .disabled(coordinator.playbackLoop.range == nil)
                .accessibilityIdentifier("loop-enabled")
                Spacer(minLength: 0)
                Button {
                    coordinator.clearLoop()
                } label: {
                    Image(systemName: "xmark.circle")
                }
                .accessibilityLabel(CoreLocalization.string("A/B-Marker löschen"))
            }
            .buttonStyle(.bordered)
            Text(verbatim: "A \(time(coordinator.playbackLoop.start)) · B \(time(coordinator.playbackLoop.end))")
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
            Text(CoreLocalization.string("Mindestens 0,25 s. Ein Sprung außerhalb A/B schaltet die Schleife aus."))
                .font(.system(size: 11)).foregroundStyle(.secondary)
            if coordinator.isPreparingLoop {
                Text(CoreLocalization.string("Schleife wird vorbereitet …")).font(.caption)
            }
            if let error = coordinator.loopError { Text(error).font(.caption).foregroundStyle(.red) }
        }
    }
}
