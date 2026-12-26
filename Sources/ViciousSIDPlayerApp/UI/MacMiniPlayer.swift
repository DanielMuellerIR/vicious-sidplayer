import SwiftUI
import ViciousSIDPlayerCore

struct MacMiniPlayer: View {
    @ObservedObject var model: MacAppModel
    @ObservedObject var coordinator: ViciousCoordinator
    @ObservedObject var listening: ListeningLibraryController
    let theme: PlayerTheme
    let toggleMiniPlayer: () -> Void

    private var canNavigateListeningEntries: Bool {
        (listening.queue?.items.count ?? model.playlist.count) > 1
    }

    var body: some View {
        let isLight = theme == .light
        let bgSecondary = isLight ? Color.macLightSidebar : Color.macDarkSidebar
        let textCol = isLight ? Color.macLightText : Color.macDarkText
        let textSecCol = isLight ? Color.macLightSecondary : Color.macDarkSecondary
        let accentCol = isLight ? Color.macLightAccent : Color.macDarkAccent

        HStack(spacing: 14) {
            ViciousAppIconOverlay()
                .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(coordinator.trackName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(textCol)
                    .lineLimit(1)
                Text(coordinator.composer)
                    .font(.system(size: 11))
                    .foregroundColor(textSecCol)
                    .lineLimit(1)
            }
            .frame(minWidth: 120, alignment: .leading)

            Spacer(minLength: 8)

            Text("\(formatTime(coordinator.elapsedSeconds)) / \(formatTime(model.currentDuration))")
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(textSecCol)
                .fixedSize()

            HStack(spacing: 12) {
                Button(action: { model.playPreviousTrack() }) {
                    Image(systemName: "backward.end.fill").font(.system(size: 13))
                }
                .buttonStyle(BorderlessButtonStyle())
                .foregroundColor(canNavigateListeningEntries ? textCol : textSecCol.opacity(0.35))
                .disabled(!canNavigateListeningEntries)
                .accessibilityLabel(CoreLocalization.string("Vorheriger Eintrag der Hörfolge"))
                .help(CoreLocalization.string("Vorheriger Eintrag der Hörfolge (⌘←)"))

                Button(action: { model.togglePlayPause() }) {
                    Image(systemName: coordinator.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17))
                }
                .buttonStyle(BorderlessButtonStyle())
                .foregroundColor(coordinator.isPlaying ? accentCol : .green)
                .accessibilityLabel(coordinator.isPlaying ? "Pause" : CoreLocalization.string("Abspielen"))
                .help(coordinator.isPlaying ? "Pause" : CoreLocalization.string("Abspielen"))

                Button(action: { model.playNextTrack() }) {
                    Image(systemName: "forward.end.fill").font(.system(size: 13))
                }
                .buttonStyle(BorderlessButtonStyle())
                .foregroundColor(canNavigateListeningEntries ? textCol : textSecCol.opacity(0.35))
                .disabled(!canNavigateListeningEntries)
                .accessibilityLabel(CoreLocalization.string("Nächster Eintrag der Hörfolge"))
                .help(CoreLocalization.string("Nächster Eintrag der Hörfolge (⌘→)"))
            }

            Button(action: { toggleMiniPlayer() }) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12))
            }
            .buttonStyle(BorderlessButtonStyle())
            .foregroundColor(textSecCol)
            .accessibilityLabel(CoreLocalization.string("Volles Fenster anzeigen"))
            .help(CoreLocalization.string("Zurück zum vollen Fenster (⌘⌥M)"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minWidth: 420, maxWidth: .infinity, minHeight: 64, maxHeight: 64)
        .background(bgSecondary)
    }

    private func formatTime(_ sec: Double) -> String {
        PlaytimeFormat.string(sec)
    }
}
