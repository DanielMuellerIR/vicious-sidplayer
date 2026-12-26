import ViciousSIDPlayerCore
import AppKit
import SwiftUI

struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        // Beim Erzeugen haengt die Ansicht noch in keinem Fenster — deshalb
        // einen Durchlauf spaeter nachsehen.
        DispatchQueue.main.async {
            if let window = view.window { onWindow(window) }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window { onWindow(window) }
        }
    }
}

struct MetaLine: View {
    let label: String
    let value: String
    let theme: PlayerTheme

    var body: some View {
        let isLight = theme == .light
        let labelColor = isLight ? Color.macLightSecondary : Color.macDarkSecondary
        let valueColor = isLight ? Color.macLightText : Color.macDarkText

        HStack(alignment: .top, spacing: 4) {
            Text(label + ":")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(labelColor)
                .frame(width: 80, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(valueColor)
                .lineLimit(1)
                .help(value)

            Spacer()
        }
    }
}

// Ziehbarer vertikaler Trenn-Handle für die Playlist-Sidebar-Breite.
struct SidebarSplitter: View {
    @Binding var width: Double
    let range: ClosedRange<Double>
    let defaultWidth: Double
    let borderCol: Color

    @State private var startValue: Double? = nil

    var body: some View {
        let thickness: CGFloat = 1
        let hitSize: CGFloat = 11

        ZStack {
            Rectangle()
                .fill(borderCol)
                .frame(width: thickness)
        }
        .frame(width: hitSize)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let base = startValue ?? width
                    if startValue == nil { startValue = width }
                    let raw = Double(value.translation.width)
                    width = min(range.upperBound, max(range.lowerBound, base + raw))
                }
                .onEnded { _ in startValue = nil }
        )
        .onTapGesture(count: 2) {
            width = defaultWidth
        }
        .onContinuousHover { phase in
            #if canImport(AppKit)
                switch phase {
                case .active:
                    NSCursor.resizeLeftRight.set()
                case .ended:
                    NSCursor.arrow.set()
                }
            #endif
        }
        .help(CoreLocalization.string("Ziehen, um die Playlist-Breite anzupassen (Doppelklick zum Zurücksetzen)"))
        .frame(width: thickness)
    }
}
