import SwiftUI
import ViciousSIDPlayerCore

public struct SIDAnalysisPanel: View {
    @ObservedObject private var coordinator: ViciousCoordinator
    private let chip: Int
    private let mode: Int
    private let isSceneActive: Bool

    public init(coordinator: ViciousCoordinator, chip: Int, mode: Int, isSceneActive: Bool = true) {
        self.coordinator = coordinator
        self.chip = chip
        self.mode = mode
        self.isSceneActive = isSceneActive
    }

    #if os(macOS)
        private let caption: Font = .system(size: 11)
        private let valueFont: Font = .system(size: 12, design: .monospaced)
        private let voiceFont: Font = .system(size: 12, weight: .semibold)
    #else
        private let caption: Font = .caption2
        private let valueFont: Font = .caption.monospaced()
        private let voiceFont: Font = .caption.weight(.semibold)
    #endif

    private var contextLabel: some View {
        Text(
            verbatim: String(
                format: "SID %d · $%04X · %d · %@", chip + 1,
                coordinator.sidBaseAddresses[chip], coordinator.modelForChip(chip), coordinator.effectiveClock.label)
        )
        .font(caption.monospaced()).foregroundStyle(.secondary)
    }
    public var body: some View {
        TimelineView(.animation(minimumInterval: 0.1, paused: !isSceneActive || !coordinator.isPlaying)) { _ in
            let live = coordinator.isPlaying || coordinator.isPaused
            let visuals = live ? coordinator.currentVisuals(chip: chip) : .silent
            let registers = live ? coordinator.currentRegisters(chip: chip) : .silent
            if mode == 1 {
                VStack(alignment: .leading, spacing: 8) {
                    contextLabel
                    ForEach(0..<3, id: \.self) { voice in
                        let pitch = SIDPitch.estimate(
                            register: visuals.frequencies[voice], clock: coordinator.effectiveClock,
                            waveform: visuals.waveforms[voice], envelope: Double(visuals.envelopes[voice]))
                        HStack(spacing: 8) {
                            Text(verbatim: "V\(voice + 1)").font(voiceFont)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(
                                        verbatim: pitch.map {
                                            String(
                                                format: "%@ · %.1f Hz · %+.0f ct", locale: CoreLocalization.locale,
                                                $0.name, $0.hertz, $0.cents)
                                        }
                                            ?? String(
                                                format: "— · %.1f Hz", locale: CoreLocalization.locale,
                                                coordinator.effectiveClock.oscillatorFrequency(
                                                    registerValue: visuals.frequencies[voice]))
                                    )
                                    .font(valueFont).lineLimit(1).minimumScaleFactor(0.8)
                                    Spacer(minLength: 0)
                                    Text(verbatim: "G\(visuals.gates[voice]) · \(Int(visuals.envelopes[voice] * 100))%")
                                        .font(caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Canvas { context, size in
                                    let width = max(0, (size.width - 22) / 12)
                                    for key in 0..<12 {
                                        let black = [1, 3, 6, 8, 10].contains(key)
                                        let rect = CGRect(
                                            x: CGFloat(key) * (width + 2), y: black ? 3 : 0,
                                            width: width, height: black ? 12 : 18)
                                        let color =
                                            pitch?.midiNote.quotientAndRemainder(dividingBy: 12).remainder == key
                                            ? Color.accentColor : Color.secondary.opacity(black ? 0.6 : 0.16)
                                        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                                    }
                                }.frame(height: 18).accessibilityHidden(true)
                            }
                        }
                        .opacity(coordinator.effectiveChannelMuted[chip * 3 + voice] ? 0.4 : 1)
                        .accessibilityElement(children: .combine)
                    }
                    Text(
                        CoreLocalization.string(
                            "Ungefähre Register-Tonhöhe, A4 = 440 Hz. Noise, kombinierte Wellenformen und Digi-Töne sind nicht verlässlich erkennbar."
                        )
                    )
                    .font(caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.padding(10)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    contextLabel
                    Text(
                        CoreLocalization.string("Geschriebene Register und emulierte OSC3/ENV3-Werte; nur Leseansicht.")
                    )
                    .font(caption).foregroundStyle(.secondary)
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(SIDRegister.offsets, id: \.self) { offset in
                                HStack(spacing: 8) {
                                    Text(
                                        verbatim: String(
                                            format: "$%04X", coordinator.sidBaseAddresses[chip] + UInt32(offset))
                                    )
                                    .foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                                    Text(verbatim: SIDRegister.label(offset)).frame(
                                        maxWidth: .infinity, alignment: .leading)
                                    Text(verbatim: String(format: "%02X", registers.registers[offset])).bold()
                                }.font(valueFont).accessibilityElement(children: .combine)
                            }
                        }
                    }
                }.padding(10)
            }
        }
    }
}
