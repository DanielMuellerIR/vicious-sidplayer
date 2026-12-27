**🌐 Sprache / Language:** [English](README.md) · [Deutsch](README.de.md)

<p align="center">
  <img src="src/AppIcon.png" width="128" alt="Vicious SID Player Icon">
</p>

<h1 align="center">Vicious SID Player</h1>

<p align="center">
  <strong>Commodore-64-SID-Chiptune-Player: Single-File-HTML5-Version, native SwiftUI-Apps für macOS und iPhone, Desktop-App und Kommandozeilen-Player für Linux und Windows.</strong>
</p>

<p align="center">
  <img src="src/Screenshot-dark.png" width="760" alt="Vicious SID Player im Dark Mode – native macOS-App mit Echtzeit-Oszilloskop, Playlist-Suche und Favoriten, hier mit „Cybernoid“ von Jeroen Tel">
  <br><br>
  <img src="src/Screenshot-light.png" width="760" alt="Vicious SID Player im Light Mode – das Erscheinungsbild folgt automatisch der Systemeinstellung">
</p>

Du kannst deine eigene Commodore-64-SID-Sammlung auf diesen Plattformen öffnen.

1. **HTML5 (`vicious-sid-player.html`)** — Eine einzelne HTML-Datei, die ohne Webserver direkt per Doppelklick aus dem Dateisystem funktioniert.
2. **Native macOS App (`Vicious SID Player.app`)** — SwiftUI-Desktop-Anwendung mit `AVAudioEngine` und Echtzeit-Oszilloskop.
3. **Native iOS-App (`ios/`)** — SwiftUI-iPhone-App mit Hintergrundwiedergabe, Sperrbildschirm-Steuerung und Ordnerimport. Du baust sie mit einem eigenen Developer-Team aus dem Quellcode. Siehe [iOS-App](#ios-app-iphone).
4. **Linux-Desktop-App (`linux/`)** — Qt-Widgets-Oberfläche mit demselben Swift-Kern, ALSA und MPRIS-Mediensteuerung; siehe [Linux](#linux-desktop-app-und-cli).
5. **Windows-Desktop-App (`windows/`)** — Qt Widgets, Swift-Kern, WASAPI und Windows-Mediensteuerung. Siehe [Windows](#windows-11-x64).

Keine der Varianten enthält SID-Dateien. Musikstücke werden per Drag & Drop, Datei-Dialog, (macOS-App) Doppelklick auf eine `.sid`-Datei im Finder oder (iOS-App) per Ordner-Import geladen.

Der Player verwendet Deutsch, wenn Deutsch die erste bevorzugte Systemsprache ist. Andernfalls verwendet er Englisch. Nach einer Änderung der Sprache die App neu starten. Der HTML5-Player übernimmt beim Neuladen die erste bevorzugte Browsersprache.

---

[Versionshinweise](RELEASE_NOTES.de.md)

## Download

- **Windows 11 x64** · [Setup 1.9.68](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.68/ViciousSIDPlayer-1.9.68-windows-x64.exe) · [SHA-256](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.68/ViciousSIDPlayer-1.9.68-windows-x64.exe.sha256)
- **macOS (Apple Silicon)** · [DMG 1.9.64](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.64/Vicious.SID.Player.dmg)
- **Linux-Desktop x86_64** · [tar.gz 1.9.68](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.68/vicious-sid-player-1.9.68-linux-x86_64.tar.gz)
- **Linux-Kommandozeile x86_64** · [.deb 1.9.69](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/cli-v1.9.69/vicious-sid_1.9.69_amd64.deb) · [SHA-256](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/cli-v1.9.69/vicious-sid_1.9.69_amd64.deb.sha256)
- **HTML5** · [Player 1.9.64](https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v1.9.64/vicious-sid-player.html)

Das Windows-Setup installiert für dein Benutzerkonto. Das Zertifikat ist selbstsigniert, daher kann Windows vor einem unbekannten Herausgeber warnen. [Installation und Updates](#windows-11-x64)

Auf dem Mac öffnest du das notarisierte DMG und ziehst die App in den Programme-Ordner. Die HTML-Datei läuft direkt im Browser. Mit `python3 build.py` kannst du sie auch aus dem Quellcode erzeugen.

SID-Dateien, Hörverlauf und importierte HVSC-Datenbanken verarbeitet der Player
lokal. Die Desktop-Apps rufen bei der Updatesuche GitHub auf. Details stehen bei
[Windows](windows/README.md#signaturen-und-selbstupdate), [Linux](linux/README.md#github-updates) und [macOS](docs/sparkle-release.md).

---

## Funktionsumfang

- **Drag & Drop**: Einzelne `.sid`-Dateien oder ganze Ordner können auf den Player gezogen werden. Die Wiedergabe startet sofort.
- **Echtzeit-Oszilloskop**: Zeigt drei Stimmen des gewählten SID-Chips (Dreieck, Sägezahn, Puls, Rauschen) mit Frequenzen, Gate-Status, ADSR-Hüllkurven und Chipmodell.
- **SID-Modellwahl (macOS und iPhone)**: Picker zwischen `Auto`, `6581` und `8580`. `Auto` folgt der in der SID-Datei hinterlegten Präferenz; die feste Wahl erzwingt das jeweilige Chip-Modell und wirkt live auf den laufenden Song (viele Tunes klingen nur auf dem ursprünglich gemeinten Chip korrekt).
- **PAL/NTSC-Taktwahl**: Folgt automatisch dem SID-Dateikopf; PAL und NTSC lassen sich in den nativen Apps und im HTML5-Player ausdrücklich wählen. Unbekannte oder für beide Standards geeignete Dateien verwenden bei Auto PAL. Die Wahl gilt auch für Seek und WAV-Export; berechnete Songlängen werden je Taktmodus getrennt gecacht.
- **Quick-Look-Vorschau (macOS-App)**: `.sid`-Datei im Finder markieren und Leertaste drücken — der Song spielt sofort, dazu erscheinen Titel, Komponist und Copyright samt Song-Umschaltung bei mehreren Subtunes. Einrichtung: siehe [Quick-Look-Vorschau](#quick-look-vorschau-für-sid-dateien-macos).
- **Wiedergabeoptionen (macOS und iPhone)**: Aktuellen Subtune, ganze Datei oder aktive Hörfolge wiederholen; bis zu 30 Sekunden ausblenden; eine eigene Endzeit festlegen; oder nach einem Timer beziehungsweise dem aktuellen Subtune stoppen. Eigene Endzeiten haben Vorrang vor HVSC und berechneten Längen und gelten auch für Suche, Positionsslider, Now Playing und WAV-Export. Der Einschlaftimer läuft während Pause weiter und übersteuert Repeat. Eine aktive Frist wird beim Start nicht wiederhergestellt.
- **Echte Songlängen (macOS und iPhone)**: Liest die HVSC-Datenbank `Songlengths.md5` (auf dem iPhone in den Einstellungen importiert; auf dem Mac wählbar oder automatisch neben der Sammlung gefunden) — Positions-Slider und Auto-Next nutzen dann die tatsächliche Länge. Songs ohne Datenbank-Eintrag analysiert die App beim ersten Abspielen im Hintergrund (sofern sie in Stille enden) und merkt sich das Ergebnis.
- **Titel-Anmerkungen (macOS und iPhone)**: Liest die `STIL.txt` der HVSC (auf dem iPhone in den Einstellungen importiert; auf dem Mac wählbar oder automatisch neben der Sammlung gefunden) und zeigt zum laufenden Titel, was im SID-Dateikopf keinen Platz hat — welche Vorlage ein Tune covert, wer die Melodie geschrieben hat, Anmerkungen zu einzelnen Subtunes. Die Datenbank gehört dem HVSC-Projekt und wird nicht mitgeliefert.
- **Hörfolgen und Warteschlange (macOS, iPhone, HTML5)**: Über **Auswahl** kannst du die Bibliothek, Suchtreffer, Favoriten oder einen Ordner als feste Folge abspielen. Ein späterer Wechsel der Suche oder des Filters ändert diese Folge nicht. Speichere Listen, füge einzelne Subtunes hinzu, markiere sie als Favoriten oder ändere mit **Als Nächstes** die Warteschlange. Gespeicherte Listen und Auswahlen enden nach dem letzten Eintrag. Die ganze Bibliothek beginnt danach von vorn. Shuffle spielt jeden Eintrag einmal pro Runde und vermeidet eine direkte Wiederholung beim Übergang. Listen bleiben ihrer Sammlung zugeordnet.
- **Ordneransicht**: Die Seitenleiste zeigt die Sammlung wahlweise als flache Titelliste oder als aufklappbaren Ordnerbaum. Der Umschalter steht im Kopf der Playlist. Suche und Favoritenfilter zeigen eine flache Trefferliste.
- **Mini-Player**: ⌘⌥M schaltet das Fenster auf eine schmale Leiste mit Titel, Spielzeit und Transport um — zum Nebenherlaufen. Zurück geht es mit demselben Kürzel; das Fenster nimmt wieder seine vorherige Größe an.
- **Fernsteuerung per URL-Schema**: Die laufende App lässt sich aus Skripten und Kurzbefehlen steuern, ohne Netzwerkdienst:

```bash
open "vicioussid://playpause"
open "vicioussid://next"
open "vicioussid://seek?seconds=90"
open "vicioussid://subtune?index=1"
open "vicioussid://track?path=Hubbard_Rob/Commando.sid"
```

Der Titelpfad gilt relativ zum Autoplay-Ordner. Absolute Pfade, `..` und alles, was keine `.sid`-Datei ist, werden abgewiesen — ein URL-Schema kann jede Webseite auslösen, deshalb gibt es hier nur Wiedergabesteuerung.
- **2SID / 3SID stereo**: Die nativen Apps spielen unterstützte Multi-SID-Tunes in Stereo. PSID v3/v4 behalten ihre Chip-eigene 6581/8580-Modellwahl; v5 verwendet ein gemeinsames Modell und unterstützt alle sieben Adresskonfigurationen mit bis zu drei Chips. HTML5 behält seine bisherige Mono-Ausgabe.
- **SID-Formatkompatibilität**: PSID v1–v5 und begrenzte Maschinencode-RSID v2–v5 verwenden Windows-1252-Texte. V5 unterstützt längere Metadaten und eingebettete Längen je Subtune; nativ gilt persönliche Endzeit → HVSC → SID-Datei → berechneter Cache → Fallback. HTML5 verwendet eine positive eingebettete Länge vor dem Sechs-Minuten-Fallback. MUS, RSID mit BASIC-Start, OPL und mehr als drei Chips erhalten konkrete Fehler. Siehe [Formate und Grenzen](docs/sid-compatibility.md).
- **Session-Restore**: Bei ausgeschaltetem Shuffle setzt die App beim Start den letzten Song an der letzten Position fort (inklusive Subtune). Auf Mac und iPhone werden auch die Hörfolge und offene **Als Nächstes**-Einträge wiederhergestellt. Das iPhone bereitet den Titel vor, ohne abzuspielen. Mit Shuffle startet eine frisch gemischte Folge; offene Wünsche bleiben erhalten. Eine Bibliotheksauswahl während laufender iPhone-Wiedergabe startet den neuen Titel sofort; aus Pause oder Stop bereitet sie ihn vor.
- **Verlauf, Lesezeichen und persönliche Notizen (macOS, iPhone und HTML5)**: Neben Musik, Listen und Folge erfasst der Verlauf echte Hörzeit samt Subtune und letzter Position. Benannte Positionsmarken und Notizen gelten für die ganze Datei oder einen Subtune. Sichtbar bleiben bis zu 2.000 Wiedergaben aus 180 Tagen; die Kennzeichnung „schon gehört“ überlebt die automatische Aufbewahrung und ermöglicht „Noch nie gehört“. Bewusstes Leeren setzt auch diese Kennzeichnung zurück und erhält Lesezeichen und Notizen. Die native Suche versteht `heard:never`, `heard:yes` und `heard:unknown`. Positionssprünge reichen bis 20 Minuten; spätere Marken bleiben mit ausdrücklichem Hinweis erhalten. Browserdaten bleiben im lokalen Browserspeicher; Musikdateien nach dem erneuten Öffnen wieder auswählen.
- **Sammlungsaustausch (macOS, iPhone und HTML5)**: Favoriten, geordnete Listen, Lieblings-Subtunes, Lesezeichen und Notizen als lokale JSON-Datei austauschen. Verlauf und Gehört-Kennzeichnung sind optional und standardmäßig aus. Listenkonflikte zeigen alle Pfade und Subtunes in ihrer Reihenfolge. Die Vorschau zeigt Inhaltszuordnung und konkrete Konflikte; ausgelassene Favoriten-/Listeneinträge müssen bestätigt werden. Musik, aktive Folge und Wiedergabeposition bleiben erhalten. Auf dem Mac „Sammlungsdaten …“, auf dem iPhone „Persönliche Sammlungsdaten …“, in HTML5 „Import / export personal collection“ öffnen. Native Apps tauschen zusätzlich persönliche Endzeiten aus; HTML5 nimmt sie ausdrücklich aus. Ältere Browser-FNV-Daten bleiben lokal erhalten, bis ausgewählte Musik belegte MD5-Identitäten liefert. Sichere Browserschreibzugriffe benötigen Web Locks. Siehe [Format und Zusammenführung](docs/personal-collection.md).
- **Sammlungsprüfung (macOS, iPhone und HTML5)**: In den persönlichen Sammlungsdaten **Prüfen / Check** wählen, um beschädigte oder nicht unterstützte Dateien, identische Inhalte und fehlende oder verschobene Verweise zu finden. Native Apps prüfen zusätzlich geladene STIL- und Songlängendaten. Den Bericht filtern, je 20 Hinweise durchblättern und alle Hinweise als JSON sichern. Nur ausdrücklich gewählte, eindeutige MD5-Treffer dürfen Favoriten, Listen, Lesezeichen, Notizen und Verlauf neu zuordnen; mehrdeutige Treffer bleiben offen. Musik und aktive Hörfolge bleiben erhalten. Native Prüfungen behalten eine lokale Inventur für spätere Verschiebungen; Verweise ohne bekannte Prüfsumme lassen sich nicht sicher wiederfinden. HTML5 prüft nur die aktuell im Browser ausgewählten Dateien und kann keine Löschung einer nicht ausgewählten Datei belegen. Dateien über 32 MiB erhalten einen ausdrücklichen Größenhinweis. Siehe [Prüfstand und Grenzen](docs/validation-1.9.42.md).
- **Metadatensuche (macOS und iPhone)**: Die Bibliothek erscheint sofort aus ihrem Dateiindex; SID-Titel, Autoren, Veröffentlichungsangaben und Chipmodelle kommen im Hintergrund hinzu. Suchwörter finden Dateinamen, Ordner und Headerangaben. Felder wie `author:"Rob Hubbard" chips:3 model:8580` oder `min:1:00 max:3:00` lassen sich kombinieren; die Dauer bezieht sich auf Subtune 1 und verwendet eigene Endzeiten vor bekannten HVSC-/SID-Datei-/Cachewerten. `duration:unknown`, `model:unknown` und `metadata:unknown` behandeln fehlende Angaben ausdrücklich. Suchansichten samt Favoritenfilter sichern, abrufen, umbenennen und löschen. Spätere Filteränderungen lassen die Hörfolge unverändert.
- **Favoriten**: Ein dauerhafter Stern pro Titel mit „nur Favoriten“-Filter.
- **Solo, Stimmen-/Chip-Mute und Filter-Bypass**: Alle neun Stimmen eines 3SID-Stücks auf Mac, iPhone und in HTML5 getrennt steuern. Mehrere Solos spielen gemeinsam; Stimmen- und Chip-Mute haben Vorrang. „Solos aufheben“ erhält die Mutes. Die Analyseauswahl gilt für die Sitzung; auch stumme Stimmen werden weiter emuliert.
- **Piano, Register und A/B-Schleifen**: Neben dem Scope je SID-Chip Piano / Hz oder Register wählen. Die Register-Tonhöhe ist angenähert; Noise, kombinierte Wellenformen und Digi-Töne haben sichtbare Grenzen. A und B mit mindestens 0,25 Sekunden Abstand setzen und die Sitzungsschleife einschalten. Ein Sprung außerhalb schaltet sie aus; Datei- oder Subtunewechsel löschen die Marker. Der native Einschlaftimer hat Vorrang. Auf dem iPhone liegen Startpunkt, Endpunkt und Wiederholen unter „Werkzeuge und Details“. Tippen auf eine Kurve schaltet die Stimme stumm oder wieder ein; der dezente Solo-Knopf liegt am rechten Rand über der Kurve.
- **Audio-Export (macOS und iPhone)**: Ausgewählte Titel und Subtunes aus der aktuellen Datei, Hörfolge oder sichtbaren Bibliothek vorab prüfen; auf dem Mac zusätzlich die ausgewählte gespeicherte Liste. Aufgelöste Endzeiten, manuelle Dauer oder den aktuellen A/B-Ausschnitt verwenden. Vollständigen Mix, aktuellen Mute-/Solo-Mix oder eine SID-Stimme mit ausdrücklicher Filterwahl rendern. Der gemeinsame Chipfilter läuft auch bei einer einzelnen Stimme weiter; getrennte Dateien lassen sich wegen Rundung und Clipping nicht garantiert bitgenau addieren. Zur Wahl stehen unkomprimiertes WAV, verlustfreies FLAC (beide 44,1 kHz / 16 Bit) und AAC in M4A mit 128, 192 oder 256 kbit/s. M4A und FLAC enthalten SID-Titel, Autor, SID-Info und Subtune-Nummer; FLAC benötigt mindestens 192 Samples (ca. 4,36 ms). Die Formate verwenden Systemcodecs ohne externen Encoder. Der Batch erhält vorhandene Dateien und behält bei Abbruch fertige Ausgaben. Auf dem Mac öffnet ⌘E die Konfiguration mit nativen Speicher-/Ordnerdialogen; das iPhone teilt fertige Dateien. Headless-WAV-Rendering bleibt über die Kommandozeile verfügbar (siehe [Headless / CLI](#headless--cli-für-skripte-und-ai-agenten)).
- **Dark / Light Mode**: Folgt automatisch der Systemeinstellung (Standard); in den Einstellungen (⌘,) lässt sich fest Hell oder Dunkel wählen, ⌘T schaltet um.
- **Lokale Hörfolgendaten im Browser**: Benannte Listen, Lieblings-Subtunes, Reihenfolge und Position liegen im Browserspeicher. Nach dem Neuladen dieselben SID-Dateien oder den Ordner erneut auswählen; Musik wird nie in der Seite gespeichert. Eine verschobene Datei lässt sich nach ausdrücklicher Bestätigung eines eindeutigen Inhaltsvergleichs in der Sammlungsprüfung wieder zuordnen. Die Wiederherstellung bereitet die Wiedergabe ohne automatischen Start vor. Unlesbare Daten bleiben erhalten; fehlender oder voller Speicher wird gemeldet.
- **Playlist mit Duplikaterkennung**: Bereits geladene Titel werden nicht doppelt aufgenommen. Die Playlist kann jederzeit geleert werden.
- **Shuffle**: Die Einstellung bleibt über Neustarts erhalten. macOS startet beim Öffnen eine frisch gemischte Folge; iPhone und HTML5 bereiten die Wiedergabe ohne automatischen Start vor.
- Mit der Standardseitenleiste lässt sich das volle Fenster auf 800 Punkte verengen; Controlgruppen wechseln dann in weitere Zeilen. Für Buttons und Menüs in der Tabfolge die **Tastaturnavigation** in den macOS-Tastatureinstellungen einschalten. VoiceOver benennt die Controls und ihren aktuellen Zustand.

In HTML5 wählen Links/Rechts, Home und End die Sammlungs-Tabs; Tab führt in den ausgewählten Bereich. Dialoge halten den Tastaturfokus und geben ihn beim Schließen zurück. Ladeknöpfe und Regler haben sprechende Namen; der fokussierte Metadatenbereich zeigt lange Texte vollständig. Auf dem iPhone haben Transport- und Subtune-Tasten mindestens 44 Punkte große Treffflächen; große Bedienungshilfen-Schrift verwendet vertikale Controlgruppen. Die iPhone-Abnahme mit VoiceOver und externer Tastatur erfolgt über die [Geräteprüfliste](ios/GERAETETEST.md).

Die Apple-Apps verwenden für das Oszilloskop einen 30-Hz-Zeichenplan. Ausgeblendete oder minimierte Mac-Fenster pausieren die Visualisierung; auf dem iPhone pausiert sie außerhalb des Wiedergabe-Tabs oder der aktiven Szene. Auch die Spielzeit wird dort langsamer gespiegelt. Wiedergabe und Songende laufen unabhängig weiter. Die [vergleichbaren CPU-Messungen](docs/validation-1.9.46.md) belegen die Zeichenlast; Akkulaufzeit braucht weiterhin einen echten Gerätetest.

**Media-Tasten**: Play/Pause, Stop und Titelsprung über F7/F8/F9, Touch Bar und AirPods — die App registriert sich als *Now Playing*-App des Systems.
- **macOS-Updates**: Sparkle sucht im Hintergrund nach signierten Updates; „Nach Updates suchen…“ im App-Menü prüft sofort. Die Installation braucht deine Zustimmung. Die erste Sparkle-fähige Version muss einmal manuell installiert werden.
- **Lokale Oberflächendateien**: HTML5-Oberfläche, Icons und Skripte sind in der erzeugten Datei enthalten. Native Visualisierungen verwenden SwiftUI Canvas; der macOS-Updater samt Lizenz liegt im App-Bundle.

---

## Bedienung & Tastenkürzel (macOS-App)

Jedes Bedienelement der App hat einen Tooltip: den Zeiger einen Moment darauf ruhen lassen, dann erscheint eine kurze Erklärung. macOS zeigt Tooltips erst nach einer Verzögerung an, deshalb übersieht man sie leicht — hier die vollständige Referenz.

**Steuerleiste**

| Element | Funktion |
|---|---|
| Titelmenü | Titel aus der Playlist auswählen. |
| Öffnen… | Eine oder mehrere `.sid`-Dateien öffnen. |
| Auto weiter | Am Ende innerhalb der Hörfolge weiter. Ein Dateieintrag spielt die verbleibenden Subtunes; ein Eintrag mit festem Subtune spielt nur diesen. |
| SID: Auto / 6581 / 8580 | Chip-Modell. `Auto` folgt der Präferenz der Datei; eine feste Wahl erzwingt das Modell und wirkt live auf den laufenden Song. |
| Auto: PAL / PAL / NTSC | C64-Takt. Auto folgt der Datei und verwendet bei fehlender oder doppelter Taktangabe PAL. Ein Wechsel baut die aktuelle Position im Hintergrund neu auf. |
| ‹ n / m › | Subtune-Navigation. Eine `.sid`-Datei kann mehrere Songs („Subtunes") enthalten; `2 / 5` heißt Subtune 2 von 5. |
| Shuffle | Verbleibende Folge mischen, jeden Eintrag einmal spielen. Die Einstellung bleibt über Neustarts erhalten; ist sie an, beginnt beim Start eine frisch gemischte Folge. |
| ↺ 15 | 15 Sekunden zurück. |
| Play / Pause | Wiedergabe starten oder pausieren (Pause behält die Position und friert das Oszilloskop ein). |
| 30 ↻ | 30 Sekunden vor. |
| Stop | Anhalten und an den Anfang zurück. |
| Positions-Slider | Springen — funktioniert auch im pausierten oder gestoppten Zustand; Play startet dann von dort. |
| Lautstärke-Slider | Wiedergabelautstärke. |
| Lautsprecher-Symbole (Oszilloskop, rechter Rand) | Jede SID-Stimme einzeln stumm-/lautschalten — die Emulation läuft weiter, nur der Audio-Beitrag entfällt. |
| SID-Chipwahl / Mischung … | Angezeigten Chip wählen oder gruppierte Mute-/Solo-Regler öffnen. Eine feste Modellwahl wirkt auf alle Chips. |
| FILTER: AN / AUS (Oszilloskop, unten links) | SID-Filter überbrücken; gefilterte Stimmen laufen dann ungefiltert. |
| Musik / Listen / Folge / Verlauf | Bibliothek, gespeicherte Hörfolgen, laufende Warteschlange oder Hörverlauf anzeigen. |
| Auswahl (Bibliothek) | Eine Auswahl ausdrücklich starten oder sichern; Suchen allein verändert die Wiedergabe nicht. |
| Papierkorb (Playlist-Kopf) | Aktuelle Bibliotheksliste und Warteschlange leeren; gespeicherte Hörfolgen bleiben erhalten. |

Titel, Komponist und Info in der Seitenleiste sowie lange Titelnamen zeigen ihren vollständigen Text ebenfalls als Tooltip, wenn er abgeschnitten ist.

**Tastenkürzel**

| Taste | Aktion |
|---|---|
| Leertaste | Play / Pause |
| ⌘P | Play / Pause |
| ⌘F | Bibliothekssuche fokussieren; bei Bedarf zum vollen Fenster wechseln |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Musik / Listen / Folge / Verlauf |
| ⌘⌥M | Volle Ansicht und Mini-Player im selben Fenster umschalten |
| ⌘→ | Nächster Hörfolgeneintrag |
| ⌘← | Vorheriger Hörfolgeneintrag |
| ⌘E | Audio-Export konfigurieren |
| ⌘T | Hell-/Dunkelmodus umschalten (wechselt auf feste Wahl; zurück zu *Automatisch* über die Einstellungen) |
| ⌘, | Einstellungen (Erscheinungsbild, Autoplay-Ordner) |

**Media-Tasten**

Die App registriert sich als *Now Playing*-App des Systems, daher funktionieren die Media-Tasten (F7 / F8 / F9), die Touch Bar und die AirPods-Steuerung: Play/Pause, Stop und Titel vor/zurück. Titel und Wiedergabeposition erscheinen zudem im Kontrollzentrum.

---

## Quick-Look-Vorschau für .sid-Dateien (macOS)

Das App-Bundle enthält die Quick-Look-Erweiterung.

1. `Vicious SID Player.app` in den Programme-Ordner ziehen (das DMG enthält eine Verknüpfung).
2. Die App einmal starten — dadurch registriert macOS die Erweiterung und den Dateityp `.sid`.
3. Wähle im Finder eine `.sid`-Datei und drücke die Leertaste. Die Vorschau startet die Wiedergabe und zeigt Titel, Komponist und Copyright. Die Subtune-Tasten funktionieren, wenn macOS Klicks an die Vorschau weitergibt.

Falls keine Vorschau erscheint:

- Prüfen, ob die Erweiterung aktiviert ist: Systemeinstellungen öffnen, nach „Erweiterungen“ suchen und unter Quick Look **Vicious SID Quick Look** aktivieren.
- Quick-Look-Cache im Terminal zurücksetzen: `qlmanage -r`, dann erneut die Leertaste drücken.
- Vorschau direkt im Terminal testen: `qlmanage -p /pfad/zu/tune.sid`.

Voraussetzung: macOS 13 oder neuer.

---

## iOS-App (iPhone)

Unter `ios/` liegt eine native SwiftUI-iPhone-App. Sie teilt sich den kompletten
Emulationskern mit der macOS-App — gleicher Parser, gleiche 6502/SID-Emulation,
gleiche Songlängen-Auflösung.

Es gibt keinen App-Store-Build. Die App wird selbst gebaut und mit einem eigenen
Apple-Developer-Team per Sideload aufs Gerät gebracht; das Projekt verzichtet
bewusst auf private APIs und liefert ein Privacy-Manifest, damit der Weg in den
App Store offen bleibt.

**Was sie kann**

- **Hintergrundwiedergabe**: Die Musik läuft bei gesperrtem Display weiter, mit
  Play/Pause, Vor/Zurück und Positionssteuerung über Sperrbildschirm,
  Kontrollzentrum und AirPods.
- **Titelauswahl**: Während laufender Musik startet das Antippen eines anderen Bibliothekstitels diesen sofort. Aus Pause oder Stop bereitet die Auswahl den Titel vor; Play startet ihn. Ohne SID-Titel erscheint der Dateiname.
- **Ordner-Import**: Einen Ordner auswählen (iCloud Drive, Nextcloud, „Auf
  meinem iPhone“) — die App läuft rekursiv hindurch, erhält die
  Unterordnerstruktur, überspringt Duplikate, zeigt Fortschritt und lässt sich
  abbrechen.
- **Finder-Dateifreigabe**: iPhone ans Kabel, Finder → Dateien, ganze Ordner per
  Drag & Drop hineinziehen. Die Bibliothek erscheint außerdem in der
  iOS-Dateien-App unter „Auf meinem iPhone“. Von außen hinzugefügte oder
  gelöschte Dateien erkennt die App selbstständig.
- **Bibliothek zurücksetzen**: alles wegwerfen und neu befüllen — Favoriten auf
  Wunsch behalten.
- Oszilloskop, Subtunes, Voice-Mute, Filter-Bypass, SID-Modellwahl, Songlängen,
  Suche, Favoriten, Shuffle, Session-Restore, Theme und Audio-Export wie auf dem
  Desktop.

Das Oszilloskop zeichnet nur im sichtbaren Wiedergabe-Tab bei aktiver App. Im
Hintergrund sinken die Zeitaktualisierungen auf einmal pro Sekunde; Audio, Auto-Next
und Sperrbildschirm-Anzeige laufen unabhängig weiter. Kompakte Bibliothekszeilen
und Musik, Listen, Folge und Verlauf über der Suche nutzen den Bildschirm besser.
Tippen auf eine Kurve schaltet die Stimme stumm; der dezente Solo-Knopf liegt
rechts darüber. Abschnittsschleifen liegen unter „Werkzeuge und Details“.

Ein sporadischer Stopp nach der Rückkehr zur App oder einem Titelwechsel wird
weiter untersucht. Die Wechseltests im Simulator bestanden; damit ist der Fehler
auf echter Hardware noch nicht als behoben belegt. Siehe [Prüfstand und Grenzen](docs/validation-1.9.49.md).

**Bauen**

Voraussetzung sind Xcode 16 oder neuer (das Projekt nutzt `objectVersion 77` mit
dateisystem-synchronisierten Gruppen, damit neue Swift-Dateien ohne Eingriff in
die Projektdatei erfasst werden) und iOS 17 oder neuer auf dem Gerät.

```bash
# Simulator — ohne Signatur, ohne Developer-Account
bash ios/scripts/build-simulator.sh
bash ios/scripts/run-tests.sh

# Echtes Gerät — braucht die eigene Apple-Developer-Team-ID
cp ios/env.example ios/.env      # dann DEVELOPMENT_TEAM eintragen
bash ios/scripts/apply-env.sh
bash ios/scripts/build-device.sh
```

`ios/.env` und die daraus erzeugte `ios/Config/Local.xcconfig` sind beide
gitignoriert, aber nicht die einzige Quelle: in der Projektdatei stehen
`DEVELOPMENT_TEAM` und Bundle-ID eingecheckt, damit ein Geräte-Build auch direkt
aus der Xcode-GUI läuft. `build-device.sh` reicht die Werte aus `ios/.env` an
`xcodebuild` weiter und überschreibt die Projektdatei damit; in der Xcode-GUI muss
man sie in der Projektdatei selbst ändern. Details stehen in
`ios/Config/Signing.xcconfig`.

Hintergrundwiedergabe und Sperrbildschirm-Steuerung sind **im Simulator nicht
belegbar** — er hat keinen echten Sperrbildschirm, keine AirPods und keine
eingehenden Anrufe. Die Prüfliste für den Test auf echter Hardware steht in
`ios/GERAETETEST.md`.

---

## Kommandozeilenanalyse mit sidcheck

Mit `sidcheck` kannst du die SID-Wiedergabe aus einem Skript analysieren.
Bei `--dump` und `--wav` steht Exit-Code `0` für eine geschriebene Ausgabedatei,
`1` für einen Fehler und `2` für einen Aufruffehler. Der standardmäßige
Absturztest liefert auch bei abgefangenen Lese- und Parserfehlern `0`.

```bash
swift build -c release          # baut .build/release/sidcheck

# Tune schneller als Echtzeit als WAV rendern (16-bit PCM, 44,1 kHz; Stereo bei Multi-SID)
.build/release/sidcheck tune.sid --wav out.wav 180 0     # 180 Sekunden, Subtune 0

# SID-Register-Zustand (Frequenz, Gate, Waveform, Hüllkurve je Stimme) als JSON
# dumpen, ein Frame alle 20 ms — z. B. für Noten- oder Sound-Parameter-Analysen
.build/release/sidcheck tune.sid --dump analyse.json 15

# Absturztest: bis zu 32 Subtunes kurz anspielen
.build/release/sidcheck tune.sid
```

---

## Windows 11 (x64)

Das x64-Paket lief auch in einer virtuellen Maschine unter Windows 11 ARM64 mit x64-Emulation. Native ARM64-Builds und Windows 10 sind ungeprüft.

Das Setup `ViciousSIDPlayer-<Version>-windows-x64.exe` installiert den Player für das aktuelle Benutzerkonto. Es bringt die Laufzeiten mit. Über **Öffnen mit** kannst du ihn für SID-Dateien auswählen. Die **Vorschau mit Vicious SID Player** im Explorer-Kontextmenü öffnet ein eigenes Fenster für bis zu 30 Sekunden und lässt Verlauf und Sitzung des Players unverändert.

Öffne Dateien mit **Strg+O** oder einen Ordner mit **Strg+Umschalt+O**. **Strg+F** sucht, **Strg+1** bis **Strg+4** wechseln die Seitenleiste und **Strg+M** schaltet den Mini-Player um. **Strg+E** öffnet den Export als WAV, FLAC oder AAC in M4A. Die App verwendet WASAPI und pausiert beim Wechsel des Standardausgangs. `vicious-sid.exe` und `sidcheck.exe` liegen im Unterordner `bin` der installierten Version.

Das Authenticode-Zertifikat ist selbstsigniert. Windows kann beim ersten Start vor einem unbekannten Herausgeber warnen. **Hilfe → Nach Updates suchen** prüft den Windows-Kanal. Die tägliche Prüfung lässt sich abschalten. Vor einer Installation nach Bestätigung prüft der Player die Ed25519-Signatur mit demselben öffentlichen Schlüssel wie auf macOS und Linux, die Paketgröße, SHA-256 und den Windows-Herausgeber. Der Starter wechselt beim nächsten Start zur neuen Version. Scheitert deren erster Start vor der Bestätigung, steht die bisherige Version als Rückfall bereit.

[Windows-Bauanleitung und Testgrenzen](windows/README.md)

## Linux (Desktop-App und CLI)

[Prüfstand 1.9.52](docs/validation-1.9.52.md).

Die Linux-Desktop-App verwendet Qt und denselben Swift-Kern wie die Apple-Apps.
Sie übernimmt Aufbau und Farben der Mac-Oberfläche: Bibliothek, Suche,
Favoriten, Hörlisten, Verlauf, Mini-Player, Oszilloskop, Piano/Hz, Register,
3SID-Mischung, Wiedergabeoptionen, A/B und WAV-Export.
In den Einstellungen bietet das Linux-Oszilloskop flüssige Animation (ca. 60 FPS,
Standard), einen sparsamen Modus mit 15 FPS und Aus. Piano und Register bleiben
verfügbar. Ausgeblendete oder minimierte Fenster und der Mini-Player halten die
Kurvenanimation an.
Desktop-Medientasten steuern Play/Pause, Stop und Nächster/Vorheriger über MPRIS,
auch bei minimiertem Fenster. Siehe [Mediensteuerung](linux/README.md#media-keys).

```bash
./build.sh
./install.sh --from-build "$PWD/build/vicious-sid-player-linux"
vicious-sid-player
```

Die App erscheint im Anwendungsmenü und unter „Öffnen mit“. Installation pro
Benutzer. Auf dem Zielrechner brauchst du kein Swift. Fensterrahmen und
Dateidialoge folgen der Linux-Umgebung. Die App bringt Geist und Geist Mono
sowie eigene Vektorsymbole mit. Unter Linux exportiert sie WAV.
**Hilfe → Nach Updates suchen …** prüft den signierten GitHub-Feed. Die
automatische Prüfung lässt sich in den Einstellungen steuern. Version 1.9.52 und früher benötigen
einmalig ein manuelles Upgrade, um den Linux-Updater zu erhalten.
[Build, Voraussetzungen und Plattformgrenzen](linux/README.md).

### CLI-Player

Zusätzlich zur Desktop-App gibt es den Kommandozeilen-Player `vicious-sid`. Beide verwenden denselben plattformneutralen Emulationskern.

**Voraussetzungen:** Swift 6.0 sowie `libasound2-dev` und `libdbus-1-dev` zum Bauen; zur Laufzeit werden `libasound2` und `libdbus-1-3` benötigt. Das Binary nutzt ALSA für Audio und D-Bus für die MPRIS2-Mediensteuerung.

```bash
sudo apt install libasound2-dev libdbus-1-dev

swift build -c release --product vicious-sid
export PATH="$PWD/.build/release:$PATH"
swift test
```

Aufruf:

```bash
vicious-sid tune.sid                    # Echtzeit-Wiedergabe über ALSA
vicious-sid tune.sid --subtune 2        # Subtune wählen (0-basiert)
vicious-sid tune.sid --seconds 30       # nach 30 Sekunden beenden
vicious-sid tune.sid --wav out.wav      # schneller als Echtzeit rendern

# Rohes PCM in eine Pipe (s16le, interleaved)
vicious-sid tune.sid --stdout | aplay -f S16_LE -r 44100 -c 2
```

Läuft ein Tune am Terminal, steuern ihn einzelne Tasten: **Leertaste** pausiert und setzt fort, **n** und **p** blättern durch die Subtunes, **q** oder **Strg-C** beendet. Hängt stdin nicht an einem Terminal — in einem Skript oder CI-Job —, entfällt die Tastatursteuerung und der Player spielt einfach.

Der Player meldet sich außerdem per **MPRIS2** am Session-Bus an, sodass Medientasten und das Sound-Applet des Desktops ihn wie jeden anderen Player steuern. Gibt es keinen Session-Bus — über SSH oder in einem Container —, läuft die Wiedergabe schlicht ohne ihn weiter.

Die Wiedergabe läuft über ALSA und funktioniert damit auch mit PipeWire und PulseAudio. Alles Menschenlesbare — Titel, Autor, Fehler — geht nach stderr, damit stdout ein sauberer Audiostrom bleibt. Exit-Codes: `0` = Erfolg, `1` = Argument- oder Parser-Fehler, `2` = I/O-Fehler.

### Paketierung

Das heruntergeladene Paket installierst du mit `sudo apt install ./vicious-sid_1.9.69_amd64.deb`. Die Hilfe zeigt `vicious-sid --help`.

`build_deb.sh` erzeugt ein Debian-Paket für die CLI mit Desktop-Eintrag
für `audio/prs.sid` und App-Symbol. Die Projektlizenz und die Lizenz der
eingebundenen Swift-Laufzeit liegen unter `/usr/share/doc/vicious-sid/`.

```bash
./build_deb.sh && sudo apt install "./vicious-sid_$(cat VERSION)_$(dpkg --print-architecture).deb"
```

Weil die Swift-Laufzeit statisch eingebunden ist, hängt das Paket nur an `libasound2` und `libdbus-1-3` — auf dem Zielrechner braucht es keine Swift-Toolchain.

Die WAV-Ausgabe ist zwischen dem macOS- (arm64) und dem Linux-Build (x86_64) byteidentisch — die Emulation rechnet auf beiden dieselben Samples, und ein Test nagelt das fest. Geprüft auf Linux Mint 22.2 (Ubuntu-24.04-Basis), x86_64, Swift 6.0.3.

---

## Technischer Hintergrund

### SID-Emulation

Der Emulator für den MOS 6581/8580 SID-Chip und den 6502-CPU-Core basiert auf **jsSID 0.9.1** von Hermit (Mihály Horváth, 2016, WTFPL-Lizenz).

Gegenüber dem Original wurden folgende Korrekturen vorgenommen:

- **6502-Opcode-Maske**: `IR & 0xF0` statt `IR & 0xC0` für implizierte Opcodes. Die fehlerhafte Maske führte dazu, dass Befehle wie `INX`, `TAY`, `PHP` und `PLP` nicht ausgeführt wurden — viele Songs blieben stumm oder froren ein.
- **AudioWorklet-Architektur**: Die Engine wurde als eigenständige Klasse implementiert statt als Unterklasse von `AudioWorkletProcessor`, was den Konstruktorfehler im Browser beseitigt.
- **Noise-Waveform und ENV3-Readback**: An die korrekte jsSID-Referenz angeglichen.
- **Swift-Port**: Korrekte 24-Bit-XOR-Verschiebungen für kombinierte Wellenformen und Array-Schutzguards gegen Out-of-Bounds-Zugriffe.
- **6581-Sampleraten**: Die freigegebene 44,1-kHz-Filterkurve exakt erhalten und ihre Integratorkoeffizienten an andere Ausgaberaten anpassen. Das beseitigt einen großen Pegelabfall bei niedrigem Cutoff und 48 kHz in nativer und HTML5-Wiedergabe.

### Architektur

| Schicht | HTML5 | macOS (Swift) |
|---|---|---|
| Parser | `sid-format.js` (gemeinsam für Oberfläche und Worklet) | `SidParser.swift` |
| DSP / Emulator | `sid-player-worklet.js` (AudioWorklet) | `ViciousProcessor.swift` (`AVAudioSourceNode`) |
| UI | Vanilla JS + CSS Custom Properties | SwiftUI + Canvas |

---

## Build

### HTML5

```bash
python3 build.py                  # → vicious-sid-player.html
python3 build.py --no-min         # ohne HTML-/CSS-Komprimierung
```

### macOS-App

Die App ist auf macOS 13 oder neuer ausgelegt. Zum Bauen brauchst du Swift 6.

```bash
bash build_app.sh                 # → "Vicious SID Player.app"
```

Die App baut ihre Playlist beim Start aus einem Autoplay-Ordner, rekursiv durchsucht (Unterordner inbegriffen). Der Ordner lässt sich in den App-Einstellungen frei wählen (App-Menü → „Einstellungen…", Cmd+,); ohne eigene Auswahl gilt `~/Music/Vicious SID Player/`. Die eigenen `.sid`-Dateien dort hineinlegen; sie werden beim Start automatisch geladen. Ein Ordnerwechsel in den Einstellungen lädt die Playlist sofort neu. Der Ordner liegt außerhalb des Repositorys und wird nie veröffentlicht.

Für Release-Builds signiert `build_app.sh` automatisch mit der Developer-ID
`Developer ID Application: Daniel Mueller (9QSWKSR4NQ)`, sofern sie im
Schlüsselbund verfügbar ist. Für einen lokalen Ad-hoc-signierten Build verwende
`SIGN_APP=0 bash build_app.sh`.

Der macOS-Build speichert private Debugsymbole unter `release-symbols/<Version>/<UUID>/`.
Jeder Build prüft die Archivprüfsummen und gleicht die Mach-O-UUIDs ab.

Die Quick-Look-Erweiterung wird als Teil des App-Bundles gebaut
(`Contents/PlugIns/ViciousSIDQuickLook.appex`) und ist damit automatisch in
jedem App-Build und DMG enthalten.

### Installieren und Release bauen

Drei Einstiegspunkte, bewusst getrennt:

```bash
./build.sh                        # baut nur, bleibt im Projektverzeichnis (Wrapper auf build_app.sh)
./install.sh                      # baut, notarisiert, installiert nach /Applications
./release.sh                      # baut, notarisiert, packt das DMG — installiert nie
```

`install.sh` und `release.sh` notarisieren zuerst die **App selbst** und heften
ihr das Ticket an. `release.sh` notarisiert danach auch das DMG und heftet
dessen Ticket an.

Das DMG enthält ein Retina-kompatibles Hintergrundbild (1x/2x TIFF via
`tiffutil`). Für feinere Steuerung lässt sich `build_dmg.sh` weiterhin direkt
aufrufen:

```bash
bash build_dmg.sh                 # → build/Vicious SID Player.dmg
bash build_dmg.sh --notarize      # DMG signieren, notarisieren und stapeln
```

Lege für die Notarisierung einmal pro Mac ein Profil im Schlüsselbund an.
Ersetze im Beispiel `DEINE_APPLE_ID` und `DEINE_TEAM_ID` durch deine Angaben.
Das Passwort fragt `notarytool` beim Einrichten ab. Der Build liest den
Profilnamen aus `NOTARY_PROFILE` oder der lokalen Git-Konfiguration.

```bash
xcrun notarytool store-credentials vicious-notary --apple-id DEINE_APPLE_ID --team-id DEINE_TEAM_ID
git config --local viciousSidPlayer.notaryProfile vicious-notary
```

### Tests

```bash
# Plattformneutraler Kern: Parser, 6502/SID-Emulation, Songlängen, Bibliothekslogik
swift test

# iOS-Glue-Schicht im Simulator: App-Modell, Info.plist-Vertrag, Privacy-Manifest
bash ios/scripts/run-tests.sh
```

---

## GitHub-Veröffentlichung

```bash
bash publish_github.sh --dry-run --release
bash publish_github.sh --release
```

Das Veröffentlichungsskript verwendet als Ziel
`https://github.com/DanielMuellerIR/vicious-sidplayer.git`, blockt versehentlich
getrackte Audio- und Release-Artefakte und erzeugt bei `--release` den passenden
GitHub-Release-Eintrag mit DMG-Asset.

Lade die Pakete und Prüfsummen der beteiligten Plattformen vor der Veröffentlichung des Entwurfs hoch.
`.github/workflows/publish-appcast.yml` signiert die Updatefeeds für macOS, Linux und Windows.
Plattformen ohne neues Paket behalten ihren bisherigen signierten Feed.
Vor dem ersten Release müssen GitHub Pages und das projektspezifische Signiersecret
wie im [Sparkle-Release-Leitfaden](docs/sparkle-release.md) eingerichtet werden.

## Herkunft

Die SID- und CPU-Emulation wurde aus dem JavaScript-Projekt **jsSID** von Hermit portiert und um die oben genannten Bugfixes erweitert. Die native macOS-App ist eine vollständige Neuimplementierung in Swift.

## Lizenz

**WTFPL** — siehe [LICENSE](LICENSE).

Die macOS-App enthält [Sparkle](https://sparkle-project.org/) unter seiner MIT-Lizenz;
der vollständige Lizenztext liegt unter `Contents/Resources/Sparkle-LICENSE.txt`.
Weitere Drittanbieterhinweise stehen bei [Linux](linux/THIRD_PARTY.md) und
[Windows](windows/THIRD_PARTY.md).
