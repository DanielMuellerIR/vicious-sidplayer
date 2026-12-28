Vicious SID Player 1.9.70 behält die gewählte Einzelstimme beim Wechsel zwischen kompatiblen Exportauswahlen. Ein aktiver A/B-Ausschnitt lässt sich auch nach dem Löschen der Wiedergabemarker abwählen. Unter Linux gelangen vollständige Dateilisten an ältere Instanzen. Debian-Pakete erhalten ihren endgültigen Namen nach der Inhaltsprüfung. Die Windows-Updateveröffentlichung prüft die Quellarchive auf erforderliche Abhängigkeiten und Lizenzen. Die Updatefeeds lassen sich auch für ältere Release-Tags aktualisieren.

Vicious SID Player 1.9.68 bringt den Desktop-Player und die Kommandozeilenwerkzeuge auf Windows 11 x64. Die Windows-App unterstützt WASAPI, den Mini-Player, eine separate Explorer-Kurzvorschau, WAV-, FLAC- und AAC-Export sowie signierte Updates mit Rückfall. Linux und Windows teilen sich die Qt-Oberfläche und können Sammlungsprüfungen als JSON speichern.

Windows und Linux verwenden Geist für die Oberfläche und Geist Mono für Zeitangaben und Register. Die größeren Beschriftungen im Oszilloskop bleiben auch in kleinen Fenstern von den Wellenformen getrennt.

Vor dem Export einer einzelnen Stimme prüft der Player alle ausgewählten Titel. Die Windows-Version erkennt auch Cloud-Dateien und holt einen unterbrochenen Austausch des Startprogramms nach.

Vicious SID Player 1.9.64 bietet auf dem Mac, dem iPhone, unter Linux und im Browser zusätzlich eine englische Oberfläche. Auch Menüs, Beschriftungen für Bedienungshilfen, Fehlermeldungen, Quick Look und die Kommandozeilenwerkzeuge sind zweisprachig. Steht Deutsch in den Spracheinstellungen an erster Stelle, startet der Player auf Deutsch, sonst auf Englisch. Nach einer Änderung der Systemsprache die App neu starten. Im Browser genügt es, nach einer Änderung der Browsersprache die Seite neu zu laden.

Vicious SID Player 1.9.63 zeigt auf iOS die Ursache eines fehlgeschlagenen Bibliotheksabgleichs an und verwendet nach erfolgreichem Import den aktuellen Index weiter. Im Webplayer hat die neueste Dateiauswahl Vorrang. Meldungen über nicht lesbare Ordner bleiben sichtbar, wenn der alternative Browserzugriff nichts findet. Quick Look verwendet bei SID-Dateien ohne Metadatentitel den Dateinamen und beendet die bisherige Vorschau beim Dateiwechsel.

Vicious SID Player 1.9.62 zeigt unter iOS bei einem fehlgeschlagenen Bibliotheksabgleich weiterhin den Importbericht an und bietet einen erneuten Abgleich an. Der Webplayer übernimmt lesbare Titel aus Ordner-Drops und nennt die nicht lesbaren Pfade.

Vicious SID Player 1.9.58 erhält schnelle Play-/Pause-Befehle am Linux-Desktop vor der ersten Titelrückmeldung. Next/Previous funktioniert auch bei Hörfolgen mit mehreren Subtunes derselben SID-Datei.

Vicious SID Player 1.9.57 korrigiert die Linux-Mediensteuerung. MPRIS-Zustandssignale verwenden die vorgeschriebenen D-Bus-Typen und melden verfügbare Aktionen nach Bibliotheksänderungen. Play/Pause startet bei Bedarf den ersten Bibliothekstitel ohne vorherige Auswahl; schnelle Befehle verwenden den aktuellen Audiozustand. Pause erhält die Position, Stop setzt sie zurück, und die Steuerung bleibt bei minimiertem oder ausgeblendetem Fenster verfügbar.

Siehe [Medientasten](linux/README.md#media-keys).

Vicious SID Player 1.9.56 korrigiert den Linux-Desktopstart mit Shuffle und gespeicherter Folge. Die Folge beginnt eine neue gemischte Runde bei Position null, auch wenn zufällig derselbe Titel gewählt wird. Explizite Folgen-Subtunes bleiben erhalten; ohne Shuffle werden Reihenfolge, Subtune und Sitzungsposition wie bisher wiederhergestellt.

Vicious SID Player 1.9.55 ergänzt signierte GitHub-Updates für die Linux-App. Automatische Prüfungen lassen sich in den Einstellungen abschalten; Hilfe → Nach Updates suchen prüft sofort. Download und Installation benötigen eine Bestätigung, erhalten die laufende Sitzung und wirken beim nächsten Start. Version 1.9.52 braucht einmalig ein manuelles Upgrade, um diese Funktion zu erhalten. Enthalten sind auch das flüssigere Oszilloskop samt Sparoptionen aus 1.9.54 und die Wiedergabekorrekturen aus 1.9.53.

Siehe [Linux-Updates](linux/README.md) und [Prüfstand](docs/validation-1.9.55.md).

Vicious SID Player 1.9.54 zeichnet das Linux-Oszilloskop unabhängig von Antworten der Audio-Engine mit etwa 60 FPS. In den Einstellungen stehen ein Sparmodus mit 15 FPS und Aus bereit; Piano und Register bleiben verfügbar. Ausgeblendete oder minimierte Fenster und der Mini-Player halten Kurvenanimation und SID-Analyseabfragen an. Unveränderte Symbole werden wiederverwendet.

Siehe [Prüfstand](docs/validation-1.9.54.md).

Vicious SID Player 1.9.53 korrigiert Wiedergabe und persönliche Daten der Linux-App. Endzeiten, Notizen und Lesezeichen bleiben an den beim Öffnen erfassten Titel und Zeitpunkt gebunden. Abgebrochene A/B-Vorbereitung blockiert keinen Sprung mehr; Sammlungsimporte beachten spätere Stop-/Pause-Aktionen. Gespeicherte Folgen behalten Reihenfolge und Subtunes nach Neustart, Metadaten aktualisieren Suchergebnisse, und wiederholte WAV-Exporte verwenden freie Dateinamen.

Vicious SID Player 1.9.52 ergänzt die Linux-Desktop-App.

- Qt Widgets folgt Layout, Controlgruppen und Themes der Mac-App und verwendet den bestehenden Swift-Kern für Audio und Bibliothek. Mini-Player, drei Analyseansichten, Metadatensuche, Favoriten, Hörlisten, Verlauf, Sammlungsübertragung, A/B-Schleifen und WAV-Export sind verfügbar.
- ALSA und MPRIS binden Audio und Mediensteuerung an den Desktop an. Die isolierte Laufzeit wird je Benutzer mit Startmenü-Eintrag, Dateiöffnen in einer einzelnen Instanz und Rückabwicklung bei gescheiterter Aktivierung installiert.
- Plattformbedingt unterscheiden sich Fensterrahmen, Menüs, Dialoge, freie Ersatzschriften und eigenständig gezeichnete Symbole. Linux exportiert WAV und verwendet den Installer für Updates; Apple-AudioToolbox-Encoder und Sparkle stehen dort nicht zur Verfügung.

Siehe [Prüfstand und Grenzen](docs/validation-1.9.52.md) sowie [Linux-Einrichtung](linux/README.md).

Vicious SID Player 1.9.51 korrigiert ausstehendes Autoplay bei der HTML5-Sammlungsreparatur.

- Ein Titel, der noch auf seinen Audiopuffer wartet, startet nach der Reparatur nicht mehr aufgrund des vorherigen Wiedergabeauftrags. Bewusstes Play bleibt danach möglich.

Vicious SID Player 1.9.50 vereinfacht die Stimmenbedienung auf dem iPhone.

- Die höheren Oszilloskopkurven nutzen die volle Breite. Tippen auf eine Kurve schaltet die jeweilige Stimme stumm oder wieder ein; die Emulation läuft weiter.
- Solo liegt als dezenter Knopf am rechten Rand über jeder Kurve. Aktive Solos sind hervorgehoben und bleiben unabhängig von der Stummschaltung.
- Die Swift-/HTML5-Paritätsprüfung lädt vor dem Samplevergleich den gemeinsamen SID-Parser wie die übrigen Webtests.

Siehe [Prüfstand](docs/validation-1.9.50.md).

Vicious SID Player 1.9.49 verbessert die iPhone-Auswahl und nutzt den Bildschirm kompakter.

- Eine Bibliotheksauswahl während laufender Musik startet den neuen Titel sofort. Aus Pause oder Stop sowie nach Wiederherstellung bleibt er vorbereitet. Ohne SID-Header-Titel zeigen die nativen Apps den Dateinamen.
- Kompakte Bibliothekszeilen und feste Sammlungs-Tabs über der Suche zeigen mehr Musik. Mute und Solo stehen neben den Kurven; Abschnittsschleife und Details sind ausklappbar. „Startpunkt“, „Endpunkt“ und „Wiederholen“ erklären die bisherigen A/B-Controls.
- Das unbekannte Songende ist als „Max. 6:00“ sichtbar. Erweiterte Wechseltests und datensparsame Systemlogs helfen bei der weiteren Prüfung eines gemeldeten Geräte-Stopps; dessen Ursache ist noch nicht abschließend belegt.

Siehe [Prüfstand](docs/validation-1.9.49.md).

Vicious SID Player 1.9.48 beachtet ausdrückliche Pause-Befehle während iPhone-Audio-Unterbrechungen.

- Ein Pause-Befehl während Siri oder einer anderen Audio-Unterbrechung widerruft das spätere automatische Fortsetzen, auch wenn die Unterbrechung den Player bereits pausiert hat.
- Die bloße Vorbereitung eines anderen Bibliothekstitels widerruft ebenfalls die alte Freigabe. Fehlende, beschädigte oder ungültige Auswahlen erhalten den bisherigen Titel und seinen Fortsetzungszustand.
- Gerätestart erklären und diese Fälle in der [iPhone-Prüfliste](ios/GERAETETEST.md) ergänzen. Die echte Geräteabnahme bleibt offen; siehe [Prüfstand](docs/validation-1.9.48.md).

Vicious SID Player 1.9.47 gleicht den 6581-Filter zwischen Ausgaberaten an.

- Die bisherige 44,1-kHz-Ausgabe bitgenau erhalten und ihre Integratorkoeffizienten in nativer und HTML5-Wiedergabe an andere Ausgaberaten anpassen. Der niedrige Cutoff-Übergang verursacht bei 48 kHz keinen großen Pegelabfall mehr.
- Alle 2048 Cutoff-Koeffizienten einmal je Emulator vorbereiten; der Audiocallback liest aus der Tabelle statt zusätzlich Potenzen zu berechnen. Für 8580-Kurve, Resonanz, warmes Mute/Bypass und A/B-Rücksprünge gelten die bestehenden Regeln weiter.

Der [Prüfstand](docs/validation-1.9.47.md) dokumentiert die freigegebene Referenz, Vergleiche und Grenzen.

Vicious SID Player 1.9.46 reduziert unnötige Zeichenarbeit.

- Mac- und HTML5-Oszilloskop auf 30 Bilder pro Sekunde begrenzen. Ausgeblendete oder minimierte Mac-Fenster pausieren ihre Visualisierungen und aktualisieren die Spielzeit einmal pro Sekunde; bei Rückkehr folgt die Anzeige ohne Neustart des Audios.
- Native Spielzeit bei sichtbarer Wiedergabeansicht mit 10 Hz spiegeln. Das iPhone-Oszilloskop pausiert auch außerhalb des Wiedergabe-Tabs; Audio, Auto-Next und Medienbefehle behalten ihre unabhängigen Abläufe.
- Die HTML5-Positionsanzeige auch in Piano- und Registeransicht fortschreiben. Verborgene Seiten überspringen Analyse-DOM-Updates; Audio und Songende bleiben aktiv.

Der [Prüfstand](docs/validation-1.9.46.md) enthält vergleichbare Messungen und Hardwaregrenzen.

Vicious SID Player 1.9.45 verbessert Tastaturzugang, angesagte Controlnamen und enge Ansichten.

- Die Mac-Bibliothekssuche mit ⌘F fokussieren und Sammlungsseiten mit ⌘1–4 wählen. Controlgruppen brechen in schmalen Fenstern um; der Mini-Player bleibt dasselbe Fenster.
- HTML5-Sammlungs-Tabs mit Pfeiltasten, Home und End bedienen. Dateiladen, Regler und vollständige Metadaten sind per Tastatur zugänglich. Dialoge halten den Fokus und geben ihn nach dem Schließen zurück; VoiceOver-Modifiertasten lösen keine Player-Kürzel aus.
- Größere iPhone-Subtune-, Transport- und Mini-Player-Tasten verwenden. Lange Metadaten brechen vollständig um; Bedienungshilfen-Schrift ordnet Analyse- und Wiedergabe-Controls vertikal an, Querformat verwendet ein niedrigeres Scope.
- Suchhilfe, Ordner-Controls, Filterzustand und Subtune-Position erhalten ausdrückliche zugängliche Namen und Werte. VoiceOver und externe Tastatur auf dem iPhone bleiben Teil der echten Geräteabnahme.

Siehe [Prüfstand](docs/validation-1.9.45.md).

Vicious SID Player 1.9.44 ergänzt SID v5 und klare Kompatibilitätsgrenzen.

- Windows-1252-Metadaten in allen unterstützten Versionen lesen. V5 unterstützt längere gemeinsame Metadaten, alle sieben Multi-SID-Adresskonfigurationen mit bis zu drei Chips und ein gemeinsames SID-Modell.
- Gültige eingebettete v5-Längen für Wiedergabe, Subtunewechsel, Suche, Prüfung und nativen Export verwenden. Der Längenanhang gelangt nicht in das C64-Programm; null bleibt unbekannt. Persönliche Endzeiten und HVSC bleiben nativ vorrangig.
- MUS, RSID mit BASIC-Start, OPL und größere Chipkonfigurationen konkret ablehnen. RSID-Header prüfen; einfache Maschinencode-IRQ-Fälle starten mit CIA-Takt. V1 und PlaySID-spezifische Dateien wiederholen die 32 Speed-Bits für höhere Subtunes.
- Den abgeleiteten Metadatencache mit der neuen Auswertung aufbauen; Musikindex und persönliche Daten bleiben erhalten.

Siehe [Kompatibilitätsgrenzen](docs/sid-compatibility.md) und [Prüfstand](docs/validation-1.9.44.md).

Vicious SID Player 1.9.43 erhält den Filterzustand stummer Stimmen.

- Stimmen- und Chip-Mute entfernen gefilterte Beiträge erst am Ausgang und erhalten den durchgehend emulierten gemeinsamen Filterzustand. Beim Entmuten entsteht kein Einschwingen durch den zuvor fehlenden Filtereingang mehr.
- Eigene Stimmenbeiträge folgen auch Routingwechseln und nativem Filter-Bypass. Vorbereitete A/B-Schleifen erhalten diese Zustände; ein vollständig stummer Chip liefert exakte Stille.

Siehe [Prüfstand](docs/validation-1.9.43.md).

Vicious SID Player 1.9.42 ergänzt Sammlungsprüfung und bewusstes Wiederfinden verschobener Verweise auf Mac, iPhone und in HTML5.

- Lesbare SID-Header, vollständige Inhaltsidentitäten, Duplikate, fehlende Dateien und verschobene Verweise prüfen, ohne Musik zu verändern. Native Prüfungen melden zusätzlich fehlende Treffer in geladenen STIL- und Songlängendatenbanken.
- Eindeutige MD5-Vorschläge vorab prüfen und nur ausgewählte Favoriten, Listen, Lesezeichen, Notizen und Verlauf neu zuordnen. Mehrdeutige Treffer und Verweise ohne belegte Identität bleiben offen; die aktive Hörfolge bleibt erhalten.
- Prüfung abbrechen, Hinweise filtern, je 20 durchblättern und den vollständigen JSON-Bericht sichern. Native Inventuren behalten offene Identitäten für spätere Prüfungen und schützen unlesbare oder neuere Inventurdateien.
- Browserimporte erhalten verschobene Verweise bis zur Bestätigung eines Prüfvorschlags. Datei- und Ordnerdrops sichern ihre Daten vor asynchroner Arbeit und funktionieren direkt in der erzeugten lokalen HTML-Datei.

Siehe [Prüfstand und Grenzen](docs/validation-1.9.42.md).

Vicious SID Player 1.9.41 ergänzt M4A und FLAC im nativen Batch-Export.

- WAV, verlustfreies 16-Bit-FLAC oder AAC in M4A mit 128, 192 oder 256 kbit/s wählen. Alle Formate nutzen dieselben Regeln für Dauer, Mix, Filter, Fade, Dateinamen und Abbruch auf Mac und iPhone.
- M4A und FLAC enthalten Titel, Autor, SID-Informationen und Subtune-Metadaten. FLAC erhält die gerenderten WAV-Samples exakt. M4A erhält die Angaben zum AAC-Encoder-Vorlauf und prüft die genaue Anzahl nutzbarer Samples.
- Kurze FLAC-Dateien verwenden eine ausdrückliche Encoder-Blockgröße; Dauern unter 192 Samples erhalten einen verständlichen Fehler. Fehlende Systemencoder werden ebenfalls klar gemeldet, ohne zusätzliche Codec-Abhängigkeit.

Siehe [Prüfstand](docs/validation-1.9.41.md).

Vicious SID Player 1.9.40 ergänzt Batch-WAV-Export mit bewusster Mixwahl auf Mac und iPhone.

- Aktuellen Subtune, alle Subtunes einer Datei, Hörfolge oder sichtbare Bibliothek vorab prüfen; auf dem Mac zusätzlich die ausgewählte gespeicherte Liste. Einträge wählen und aufgelöste Dauerquellen, Dateinamen und Ausgabegröße vor dem Rendern sehen.
- Vollständigen Mix, aktuelle Mute-/Solo-Auswahl oder eine SID-Stimme rendern, mit Filterwahl, gemeinsamen Modell-/Takt-/Fade-Optionen und optionalem A/B-Ausschnitt. Einzelstimmen erhalten den Chipfilterzustand; Rundung und Clipping erlauben keine Zusage bitgenauer Addition.
- Vorhandene Batch-Dateien erhalten kollisionsfreie neue Namen und bleiben auch bei einem Rennen nach der Vorschau geschützt. Abbruch entfernt die unfertige Ausgabe und erhält fertige Dateien. Mac-Speicherfenster und iPhone-Teilen verwenden denselben Exportplan, ohne die Wiedergabe zu verändern.
- Dateien mit erstem und drittem SID-Slot erhalten nun beide Chips in Stereo-Wiedergabe und WAV-Ausgabe.

Siehe [Prüfstand](docs/validation-1.9.40.md).

Vicious SID Player 1.9.39 ergänzt Piano-/Frequenz- und Registeransichten je Chip sowie A/B-Schleifen auf Mac, iPhone und HTML5.

- Effektive PAL-/NTSC-Frequenzen, angenäherte Noten und emulierte Registerwerte anzeigen. Noise, kombinierte Wellenformen und Digi-Töne haben sichtbare Tonhöhengrenzen; Register sind ausschließlich lesbar.
- Temporäre A/B-Marker setzen und den Abschnitt ohne weiteren Verlaufseintrag oder Auto-Next wiederholen. Pause erhält die Schleife; Stop erhält die Marker. Ein Sprung außerhalb schaltet sie aus, eine neue Datei oder ein neuer Subtune löscht sie. Der native Schlafablauf beendet die Wiedergabe.
- Lange A-Positionen werden außerhalb des Audiocallbacks vorbereitet. Rücksprünge übernehmen den vorbereiteten CPU-, Speicher-, Oszillator-, Hüllkurven- und Filterzustand in vorhandene Puffer.

Siehe [Prüfstand](docs/validation-1.9.39.md).

Vicious SID Player 1.9.38 korrigiert Importwiederherstellung, persönliche Datensicherung und Hörfolgensteuerung.

- Ein abgebrochener Import hinterlässt keinen leeren Arbeitsordner mehr, der den Start sperrt. macOS warnt vor dem Beenden, wenn persönliche Endzeiten nicht gesichert werden konnten, und erlaubt einen neuen Versuch.
- „Hörfolge beenden“ auf dem iPhone schließt das Hörintervall ab. Native Subtunewechsel zählen das erste Intervall im Verlauf mit.
- Ein persönlicher Datenimport bringt nach dem Zurücksetzen keine alten iPhone-Bibliothekseinträge mehr zurück. macOS zieht einen während des Imports geänderten Autoplay-Ordner nach der Übernahme nach.
- Listenkonflikte zeigen alle geordneten Pfade und Subtunes, auch bei gleichem Namen und gleicher Eintragszahl. In HTML5 stellt verspätetes Laden weder eine beendete Hörfolge noch eine geleerte Bibliothek wieder her.

Siehe [Prüfstand](docs/validation-1.9.38.md).

Vicious SID Player 1.9.37 ergänzt getrennte Mute- und Solo-Regler für bis zu drei SID-Chips auf Mac, iPhone und in HTML5.

- Angezeigten Oszilloskop-Chip samt Modell wählen, jede der neun Stimmen steuern oder einen ganzen Chip stummschalten. Mehrere Solos wirken gemeinsam; Mutes haben Vorrang und bleiben nach „Solos aufheben“ erhalten.
- Die Mischung bleibt bei Pause, Seek und Emulator-Neuaufbau erhalten. Solos nicht vorhandener Chips schalten Stücke mit weniger Chips nicht stumm. Die Analyseauswahl gilt nur für die Sitzung; Musik und persönliche Exportdaten bleiben erhalten.
- Native und Web-Mischung, Zustandswechsel und echte Oberflächen sind geprüft. Siehe [Prüfstand](docs/validation-1.9.37.md).

Vicious SID Player 1.9.36 ergänzt den Sammlungsaustausch im eigenständigen HTML5-Player.

- Native Sammlungsdateien mit konkreter Konfliktwahl, widerrufbarer Pfadannahme und optionalem Verlauf importieren. Heruntergeladene Browserdaten verwenden dasselbe native Format und erhalten geordnete Listenduplikate sowie genaue Lesezeichenpositionen.
- Belegte Musikbytes liefern MD5-Identitäten; ältere FNV-Daten und ursprüngliche Ablagen bleiben geschützt. Browserschreibzugriffe teilen sich einen Web Lock und behandeln unterbrochene Zwei-Dokument-Importe. Ohne Browserunterstützung bleiben persönliche Daten schreibgeschützt.
- Native persönliche Endzeiten sind in HTML5 ausdrücklich ausgenommen; das Originalarchiv bleibt unverändert. Die lokale Einzeldatei bleibt ohne Server nutzbar. Siehe [Prüfstand](docs/validation-1.9.36.md).

Vicious SID Player 1.9.35 ergänzt den Sammlungsaustausch auf Mac und iPhone.

- Ausgewählte Favoriten, geordnete Hörfolgen, Lieblings-Subtunes, Lesezeichen, Notizen und persönliche Endzeiten als lokale JSON-Datei exportieren. Verlauf ist optional und standardmäßig aus.
- Vor der Zusammenführung Dateiidentität, konkrete Konflikte und ausgelassene Einträge prüfen. Vorhandene Werte bleiben erhalten, bis du die importierten Werte auswählst. Aktive Folge, Wiedergabeposition und Timer bleiben erhalten.
- Unterbrochene Importe werden vor dem Laden persönlicher Daten behandelt; geänderte, beschädigte und neuere Dateien bleiben geschützt. Der HTML5-Austausch folgt separat. Siehe [Prüfstand](docs/validation-1.9.35.md).

Vicious SID Player 1.9.34 bereitet das portable Sammlungsformat und die Zusammenführung mit Konfliktwahl im gemeinsamen Core vor.

- Relative Pfade und MD5-Inhaltsfingerabdrücke unterscheiden verschobene, fehlende, geänderte und mehrdeutige Dateien. Wiederholter Import erhält Listenidentitäten und addiert Hörzeit nicht doppelt.
- Lesezeichen, Datei-/Subtunenotizen und persönliche Endzeiten erhalten ausdrückliche Konflikte. Verlauf ist optional und standardmäßig ausgeschaltet. Die Import-/Exportoberfläche ist noch in Arbeit; der Sammlungsaustausch ist in den Apps noch nicht verfügbar.

Vicious SID Player 1.9.33 schützt gespeicherte Hörlisten und Wiedergabeeinstellungen vor externen Änderungen. Vorübergehende Wiedergabeoptionen bleiben bei schreibgeschützter Ablage verfügbar.

- Vor verzögertem Speichern oder einem späteren Import bleiben vorhandene, geänderte, beschädigte und neuere persönliche Daten erhalten.
- Die erste Speicherkomponente für den Sammlungsaustausch ist einschließlich Rücksetzen und Wiederherstellung nach Prozessende geprüft. Import/Export und Konfliktvorschau sind weiter in Arbeit. Siehe [Prüfstand](docs/validation-1.9.33.md).

Vicious SID Player 1.9.32 ergänzt Hörverlauf, Lesezeichen und persönliche Notizen auf Mac, iPhone und im eigenständigen HTML5-Player.

Automatisierte Prüfungen und die Sichtprüfung der nativen Apps und HTML5 sind bestanden. Siehe [Prüfstand](docs/validation-1.9.32.md).

- Der Verlauf steht neben Musik, Listen und Folge. Er erfasst tatsächliche Hörzeit ab zehn Sekunden oder der Hälfte eines bekannten kurzen Subtunes. Ein Positionssprung zählt nicht als Hörzeit; ein vorbereiteter iPhone-Titel erscheint erst nach gestarteter Wiedergabe.
- Benannte Lesezeichen führen zur Datei, zum Subtune und zur Position zurück. Persönliche Notizen gelten für die ganze Datei oder einen Subtune. Fehlende oder geänderte Dateien bleiben sichtbar und spielen nicht unbemerkt einen anderen Titel ab.
- `heard:never`, `heard:yes` und `heard:unknown` ergänzen die strukturierte Suche. Der Verlauf bewahrt bis zu 2.000 Wiedergaben aus 180 Tagen; der Gehört-Index bleibt beim automatischen Kürzen erhalten. Bewusstes Leeren setzt auch diesen Index zurück und erhält Lesezeichen und Notizen.
- Persönliche Daten bleiben lokal. Nicht unterstützte, beschädigte oder extern geänderte Daten werden erhalten. Der Mac wartet beim Beenden auf ausstehende Verlaufsspeicherung; das iPhone sichert beim Wechsel in den Hintergrund. Im Browser müssen Musikdateien nach einem Neustart erneut ausgewählt werden.
- Lesezeichen nach 20 Minuten bleiben mit einem ausdrücklichen Hinweis auf die Sprunggrenze gespeichert; Abspielen von Anfang bleibt möglich. Der plattformübergreifende Datenaustausch ist separat geplant.

Vicious SID Player 1.9.31 ergänzt Wiedergabeoptionen für macOS und iPhone.

- Subtune, Datei oder Hörfolge wiederholen, bis zu 30 Sekunden ausblenden, persönliche Endzeiten setzen oder nach einem Timer beziehungsweise dem aktuellen Subtune stoppen. Native Wiedergabe, Suche und Export verwenden dieselben Dauerregeln.
- Der Einschlaftimer verwendet eine monotone Frist, läuft bei Pause weiter und hat Vorrang vor Repeat. Er wird beim Start nicht wiederhergestellt; nach Ablauf braucht das iPhone eine ausdrückliche Wiedergabeaktion.

Siehe [Prüfstand](docs/validation-1.9.31.md).

Vicious SID Player 1.9.30 ergänzt native Metadatensuche und gespeicherte Bibliotheksansichten.

- Titel, Autoren, Ordner, Chipmodelle und bekannte Dauern durchsuchen, während Metadaten im Hintergrund geladen werden. Feldfilter kombinieren und benannte Suchen samt Favoritenfilter sichern.
- Suchänderungen lassen die aktive Hörfolge unverändert. Unbekannte Metadaten und Dauern bleiben ausdrücklich erkennbar; neuere oder beschädigte Suchdaten bleiben erhalten.

Siehe [Prüfstand](docs/validation-1.9.30.md).

Vicious SID Player 1.9.29 bringt Hörlisten und Warteschlangen auf iPhone und HTML5.

- Listen und Lieblings-Subtunes sichern, Einträge als Nächstes einreihen und die aktive Folge umordnen. Vorbereitete iPhone-Titel und wiederhergestellte Browserauswahlen starten nicht automatisch.
- Browserdaten bleiben lokal; Musikdateien nach einem Neustart erneut auswählen. Unlesbarer oder fehlender Speicher wird gemeldet, ohne vorhandene Daten zu verwerfen.

Siehe [Prüfstand](docs/validation-1.9.29.md).

Vicious SID Player 1.9.28 ergänzt gespeicherte Subtune-Listen und eine Hörfolge auf dem Mac.

- Bibliothek, Suchtreffer, Favoriten oder Ordner ausdrücklich als Folge starten. Spätere Suchen und Änderungen an der gespeicherten Liste verändern die aktive Kopie nicht.
- Einträge mit festem Subtune spielen diesen, Dateieinträge auch die verbleibenden Subtunes. Listen und Auswahlen enden; die gesamte Bibliothek läuft in Durchläufen weiter. Shuffle vermeidet unmittelbare Wiederholungen am Übergang.
- Listenidentitäten, offene Als-Nächstes-Einträge und Position über Neustarts und Bibliothekswechsel erhalten. Beschädigte oder neuere persönliche Daten bleiben unangetastet.

Siehe [Prüfstand](docs/validation-1.9.28.md).

Vicious SID Player 1.9.27 ergänzt PAL-/NTSC-Timing in nativer, HTML5- und CLI-Wiedergabe.

- Auto folgt dem SID-Header und verwendet PAL bei unbekannter oder doppelter Taktangabe. Die ausdrückliche Taktwahl gilt auch für Seek, nativen Export und taktabhängige berechnete Längen; im CLI über `--clock auto|pal|ntsc`.
- Die Minifizierung des Single-File-HTML5-Players erhält den Inhalt von Strings und Template-Literalen.

Siehe [Prüfstand](docs/validation-1.9.27.md).

Vicious SID Player 1.9.26 ergänzt Sparkle-Updates für die macOS-App.

- Die App sucht im Hintergrund nach signierten Updates. „Nach Updates suchen…“ im App-Menü prüft sofort; die Installation braucht deine Zustimmung.
- Der Release-Workflow prüft das notarisierte DMG und signiert den Updatefeed. Feed- und Archivsignatur werden vor Veröffentlichung gegen den öffentlichen Schlüssel der ausgelieferten App geprüft.
- Die erste Sparkle-fähige Version muss einmal manuell installiert werden. Vor dem ersten Feed müssen GitHub Pages und das Signiersecret eingerichtet werden.

## Frühere Änderungen

Vicious SID Player 1.9.25 korrigiert Seek, Bibliotheksimport und das Zurücksetzen auf iOS.

- Beim nativen Seek gilt die Stummschaltung schon während des Vorspulens. Dadurch stimmt der Filterzustand an der Zielposition.
- Große flache Importe lesen jeden Zielordner einmal je Auftrag. Die Duplikaterkennung berücksichtigt weiterhin nummerierte Varianten, Nummernlücken und Unicode-Groß-/Kleinschreibung.
- Während des Zurücksetzens auf iOS starten Titel- und Subtunewechsel keine neuen Songlängenschätzungen.
- Release-Tags behalten den geprüften Branch-Commit auch dann, wenn ein Tag genauso heißt wie der Branch.

Vicious SID Player 1.9.21 macht die macOS-App tauglich für eine echte Sammlung.
An 50.001 Dateien geprüft — der Größe einer vollständigen High Voltage SID
Collection — stürzte die Vorversion beim Start ab. Jetzt startet sie im
Sekundenbruchteil und bleibt stehen. Dazu kommen die Ordneransicht, die die
iPhone-App schon hatte, die Titel-Anmerkungen der HVSC (STIL), ein Mini-Player,
eine Fernsteuerung über ein URL-Schema und etwa die Hälfte der bisherigen
Prozessorlast. Die iPhone-App bekommt dieselben Anmerkungen und eine Korrektur,
die sie sonst nach einem Neustart des System-Audiodienstes verstummen ließe.

## Große Sammlungen unter macOS

- **Kein Absturz mehr bei großer Bibliothek.** Zwei unabhängige Ursachen, beide
  durch Messung gefunden: Der Titelwähler „TUNE:" war ein Auswahlmenü über die
  ganze Playlist — macOS baut daraus ein Menü mit einem Eintrag je Titel, bei
  50.001 Titeln 5,2 GB Arbeitsspeicher — und die Titelliste legte jede Zeile
  sofort an, was den Ansichtsaufbau von SwiftUI sprengte. Der Wähler zeigt jetzt
  einen begrenzten Ausschnitt rund um den laufenden Titel, und die Liste baut nur
  die Zeilen, die sie zeigt. Ergebnis: 340 MB statt Absturz.
- **Der Bibliotheks-Scan läuft im Hintergrund.** Die Liste steht sofort aus dem
  gespeicherten Index, die Wiedergabe beginnt vor dem Ende des Scans; das
  Ergebnis wird danach nachgezogen, und der laufende Titel wird über seine
  Identität wiedergefunden statt über seine Position in der Liste.
- **Ordneransicht.** Die Seitenleiste zeigt die Sammlung wahlweise als flache
  Titelliste oder als aufklappbaren Ordnerbaum mit Titelzahl je Ordner,
  umschaltbar im Kopf der Playlist. Alles auf- und zuklappen inbegriffen; der
  aufgeklappte Zustand überlebt einen Neustart. Suche und Favoritenfilter zeigen
  weiterhin die flache Trefferliste.
- Zugeklappte Ordner kosten nichts: Bei 50.001 Titeln zeichnet der Baum 100
  Zeilen statt 50.100.

## Titel-Anmerkungen der HVSC (STIL)

- Die App liest die `STIL.txt` der High Voltage SID Collection und zeigt, was im
  SID-Dateikopf keinen Platz hat: welche Vorlage ein Stück covert, wer die
  Melodie geschrieben hat, Anmerkungen zu einzelnen Subtunes — geordnet vom
  Subtune über die Datei zum Ordner.
- Unter macOS wird die Datei automatisch unter `DOCUMENTS/` im oder über dem
  Autoplay-Ordner gefunden oder in den Einstellungen ausgewählt. Unter iOS wird
  sie einmal importiert, wie die Songlängen-Datenbank.
- Zugeordnet wird über den Pfad unterhalb der HVSC-Wurzel; bei Sammlungen, die
  aus der HVSC herauskopiert wurden, über ein eindeutiges Pfadende. Mehrdeutige
  Treffer werden verworfen — eine falsche Anmerkung ist schlechter als keine. Die
  Datenbank selbst liegt nicht bei, sie gehört dem HVSC-Projekt.

## Mini-Player und Fernsteuerung

- **Mini-Player** (⌘⌥M): Das Fenster schrumpft auf eine schmale Leiste mit
  App-Symbol, Titel, Komponist, Spielzeit und Transportsteuerung und nimmt mit
  demselben Kürzel wieder seine vorherige Größe an.
- **Fernsteuerung über ein URL-Schema**, für Skripte und Kurzbefehle:
  `open "vicioussid://next"`, `playpause`, `stop`, `previous`,
  `seek?seconds=90`, `subtune?index=1`, `track?path=Hubbard_Rob/Commando.sid`.
  Bewusst kein HTTP-Server: Ein URL-Schema wird lokal zugestellt und öffnet
  keinen Port. Weil es jede Webseite auslösen kann, gibt es ausschließlich
  Wiedergabesteuerung — Titelpfade müssen unterhalb des Autoplay-Ordners liegen
  und auf `.sid` enden, alles andere wird abgewiesen, bevor es die App erreicht.

## Geschwindigkeit

- Die Prozessorlast im laufenden Betrieb ist von 48 % auf 31 % eines Kerns
  gefallen. Die Ursache war weder die Emulation noch das Zeichnen: Die
  Anzeigewerte je Stimme (Hüllkurve, Frequenz, Gate, Wellenform, Pulsbreite)
  wurden 50-mal je Sekunde veröffentlicht und warfen dabei jedes Mal die
  komplette Oberfläche neu auf. Die Oszilloskope holen sie sich jetzt beim
  Zeichnen, und die Spielzeit wird nur weitergegeben, wenn sie sich um mindestens
  ein Zehntel geändert hat.

## Korrekturen seit 1.9.0

- **Songlängen mit Windows-Zeilenenden wurden vollständig ignoriert.** Die HVSC
  liefert `Songlengths.md5` mit CRLF aus, und in Swift ist `"\r\n"` ein einzelnes
  Zeichen — beim Trennen an `"\n"` entstand eine einzige Riesenzeile und damit
  kein einziger Eintrag.
- Eine präparierte Datenbank mit unendlicher oder absurder Dauer erreicht weder
  Positionsregler noch automatisches Weiterschalten.
- Eine fehlerhafte SID-Datei mit absurder Subtune-Zahl bringt den Parser nicht
  mehr zum Absturz.
- Die Puls-Wellenform der nativen Engine stimmte nur zufällig mit der
  HTML5-Engine überein; beide folgen jetzt derselben Definition.
- Quick Look konnte bei einer Datei abstürzen, deren Spielzeit sich nicht
  berechnen ließ.
- Playlist, Duplikatprüfung, Suche, Favoriten und die Rechnung für den nächsten
  Titel sind aus der macOS-Ansicht in den gemeinsamen Kern gewandert, ebenso die
  Songlängen-Auflösung — beide Apps folgen jetzt derselben geprüften Regel statt
  zwei ähnlichen.
- Die Titel-Identität ist unter macOS der Pfad relativ zum Autoplay-Ordner. Zwei
  gleichnamige Dateien in verschiedenen Ordnern sind zwei Titel; vorher blieben in
  einer nach Komponisten sortierten Sammlung ganze Ordner unerreichbar.
- **iOS:** Nach einem Neustart des System-Audiodienstes baute die App den Titel
  zwar neu auf, benutzte aber weiter die ungültig gewordene `AVAudioEngine` — sie
  wäre dauerhaft stumm geblieben, während Titel und Status richtig aussahen. Die
  Engine wird jetzt neu angelegt.
- **Linux-CLI:** Die Pfeiltasten schalten den Subtune. Escape-Sequenzen werden
  zusammengesetzt, statt als einzelne Buchstaben durchzufallen.
- Der Trenner der Seitenleiste zappelt nicht mehr, und die Kopfzeile behält ihre
  Beschriftungen auch bei minimaler Fensterbreite.

## Prüfung

- 192 Tests in der Swift-Suite, darunter der neue Ordnerbaum, der STIL-Parser,
  die Prüfung der Fernsteuerbefehle, der Tastendecoder des Terminals und der
  erste Test des Audio-Koordinators überhaupt.
- Die macOS-App wurde an einer synthetischen Sammlung aus 50.001 Dateien
  gemessen: Speicher, Prozessorlast und Scandauer, dazu Fensteraufnahmen von
  Ordnerbaum, Anmerkungen und Mini-Player. Die Sammlung entstand lokal und wurde
  danach gelöscht.
- Die iPhone-App baut ohne Warnungen aus eigenem Code, ihre Simulator-Suite ist
  grün.
- Hintergrundwiedergabe, Sperrbildschirm, AirPods, Anrufe, Kopfhörerabziehen und
  ein Media-Services-Reset sind **im Simulator nicht belegbar** und werden
  deshalb nicht als geprüft ausgegeben. Die Prüfliste für echte Hardware steht in
  `ios/GERAETETEST.md`.
- Die Titel-Anmerkungen wurden gegen eine nachgebaute `STIL.txt` im
  dokumentierten Format geprüft, nicht gegen eine echte Datei der HVSC — hier lag
  keine vor.
- Es liegen keine SID-Musikdateien bei. Der HTML5-Player entsteht lokal aus den
  Quellen des Repositorys mit `python3 build.py`.

Voraussetzung: macOS 13 oder neuer für die native App, iOS 17 oder neuer und
Xcode 16 oder neuer für die iPhone-App. Die Linux-CLI braucht die
Laufzeitbibliotheken von ALSA und D-Bus.
