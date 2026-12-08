import SwiftUI

public enum PlayerTheme: String, CaseIterable, Identifiable {
    case light = "macOS Hell (Apple Classic)"
    case dark = "macOS Dunkel (Sleek Obsidian)"

    public var id: String { self.rawValue }
}

public extension Color {
    // macOS Light Mode Colors
    static let macLightSidebar = Color(red: 245 / 255, green: 245 / 255, blue: 247 / 255)
    static let macLightSurface = Color.white
    static let macLightBorder = Color(red: 211 / 255, green: 211 / 255, blue: 211 / 255)
    static let macLightText = Color(red: 29 / 255, green: 29 / 255, blue: 31 / 255)
    static let macLightSecondary = Color(red: 104 / 255, green: 104 / 255, blue: 109 / 255)
    static let macLightAccent = Color(red: 0 / 255, green: 122 / 255, blue: 255 / 255)  // Apple Blue
    static let macLightWarning = Color(red: 158 / 255, green: 82 / 255, blue: 5 / 255)

    // macOS Dark Mode Colors
    static let macDarkBg = Color(red: 30 / 255, green: 30 / 255, blue: 30 / 255)
    static let macDarkSidebar = Color(red: 45 / 255, green: 45 / 255, blue: 47 / 255)
    static let macDarkSurface = Color(red: 20 / 255, green: 20 / 255, blue: 22 / 255)
    static let macDarkBorder = Color(red: 60 / 255, green: 60 / 255, blue: 62 / 255)
    static let macDarkText = Color.white
    static let macDarkSecondary = Color(red: 165 / 255, green: 165 / 255, blue: 165 / 255)
    static let macDarkAccent = Color(red: 10 / 255, green: 132 / 255, blue: 255 / 255)  // Apple Dark Blue
}

#if canImport(AppKit)
    import AppKit
#endif

// macOS App Icon fuer die Fenster-Kopfzeile
public struct ViciousAppIconOverlay: View {
    public init() {}
    public var body: some View {
        #if canImport(AppKit)
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 48, height: 48)
            } else if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
                let icon = NSImage(contentsOf: iconURL)
            {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 48, height: 48)
            } else {
                fallbackView
            }
        #else
            fallbackView
        #endif
    }

    private var fallbackView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.macLightAccent.opacity(0.15))
            Image(systemName: "music.note")
                .font(.system(size: 22))
                .foregroundColor(.macLightAccent)
        }
        .frame(width: 48, height: 48)
    }
}
