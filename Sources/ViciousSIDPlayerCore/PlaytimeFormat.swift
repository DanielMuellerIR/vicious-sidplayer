import Foundation

public enum PlaytimeFormat {

    /// Formatiert Spielzeit als M:SS oder H:MM:SS. Der Positionsregler kann
    /// kurzzeitig negative oder nicht endliche Werte liefern.
    public static func string(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        // Vor der Umwandlung nach Int deckeln: Ohne die Grenze stürzt `Int(...)`
        // bei absurd großen Werten ab. 100 Stunden sind jenseits von allem, was
        // ein SID-Tune je erreicht, und bleiben sicher im Int-Bereich.
        let total = Int(min(seconds, 360_000).rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}
