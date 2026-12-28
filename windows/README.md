# Vicious SID Player für Windows 11 x64

Die Qt-Widgets-Oberfläche in [desktop/vicious_sid](../desktop/vicious_sid) verwendet dieselben
Swift-Bausteine wie der Linux-Player. Die Engine verarbeitet SID-Dateien lokal. Sie tauscht
JSON über anonyme Pipes mit der Oberfläche aus und spielt über WASAPI. Der Windows-Host
bindet die Mediensteuerung an das Hauptfenster. Eine zweite Instanz übergibt Dateien und
`vicioussid://`-Befehle über eine benutzerbeschränkte lokale Verbindung.

Das x64-Paket wurde auf Windows 11 x64 und unter x64-Emulation in einer Windows-11-ARM64-VM
geprüft. Der Updater prüft auf beiden Systemen die Architektur der eingebetteten Laufzeit.
Eine native ARM64-Ausgabe und Windows 10 wurden nicht getestet.

## Installation und Benutzung

1. Starte `ViciousSIDPlayer-<Version>-windows-x64.exe`. Das Setup installiert für das aktuelle
   Konto unter `%LOCALAPPDATA%\Programs\ViciousSIDPlayer`. Es enthält Python, Qt, Swift und
   die benötigten Laufzeitbibliotheken. Die Authenticode-Signatur ist selbstsigniert.
   Windows kann einen unbekannten Herausgeber melden. Prüfe Quelle und Fingerabdruck
   anhand von [windows-publisher.txt](../config/windows-publisher.txt).
2. Öffne den Player über das Startmenü. Die SID-Sammlung bleibt an ihrem Speicherort.
   Wähle den Musikordner in den Einstellungen oder öffne eine Datei über **Strg+O**.
   Als erste Vorgabe dient der Unterordner `Vicious SID Player` im Windows-Musikordner.
3. Über **Öffnen mit** kannst du den Player mit `.sid` verknüpfen. Die separate Vorschau
   im Explorer-Kontextmenü endet beim Schließen oder nach 30 Sekunden. Du findest sie
   gegebenenfalls unter **Weitere Optionen anzeigen**. Der Explorer-Vorschaubereich
   selbst bleibt unverändert.
4. Über **Strg+E** exportierst du WAV, FLAC oder AAC/M4A. FFmpeg und FFprobe laufen lokal.
   Ein Wechsel des Standardausgangs pausiert die Desktop-Wiedergabe. Bei der Fortsetzung
   passt WASAPI das bisherige PCM-Format an das neue Gerät an.
5. Beende Player und Vorschaufenster vor der Deinstallation. Einstellungen, Notizen,
   Suchansichten und Verlauf bleiben in `%LOCALAPPDATA%\Vicious SID Player` erhalten.
   Nutze für den Austausch zwischen Plattformen den JSON-Export der Sammlungsdaten.

Der Starter `ViciousSIDPlayerLauncher.exe` bleibt beim Versionswechsel am selben Ort.
Für die Kommandozeile liegt unter `versions\<Version>\bin` jeweils die zur App gehörige
Version von `vicious-sid.exe` und `sidcheck.exe`. Die Subtunes der CLI beginnen bei null.

```powershell
.\vicious-sid.exe .\beispiel.sid --subtune 0 --seconds 60
.\vicious-sid.exe .\beispiel.sid --wav .\export.wav --seconds 30 --clock pal
```

## Aus den Quellen bauen

Verwendet werden PowerShell ab 7.2, Visual Studio 2022 mit C++ für x64 und Windows SDK,
[Swift 6.4.4 für Windows](https://www.swift.org/install/windows/) und für das Setup Inno Setup 6.
Alle Aufrufe starten im Projektverzeichnis. Der Swift-Build verwendet das native
SwiftPM-Bausystem. Der Release-Build legt die Produkte in `.build/windows-distribution`
ab. Beim Paketbau kommen die Sprachdateien separat hinzu, damit die Programme keinen
absoluten SwiftPM-Ressourcenpfad enthalten.

```powershell
.\windows\build.ps1 -Action test -AudioDirectory build\windows-audio
.\windows\build.ps1 -Action build
.\windows\native.ps1 -Destination build\native
.\windows\stage.ps1 -Destination build\player -NativeDirectory build\native -AudioDirectory build\windows-audio
.\windows\test.ps1 -Bundle build\player -Evidence build\checks -LargeLibrary
```

`stage.ps1` erwartet einen neuen Zielordner. Ohne `-AudioDirectory` beim Test überspringt SwiftPM die Tests mit externen Encodern. Die Parameter `-SwiftRuntime` und
`-VCRuntime` erlauben abweichende Laufzeitpfade. `python.ps1` lädt die in [python.json](python.json)
festgelegten Archive in einen Cache und vergleicht jeden SHA-256-Wert vor dem Entpacken.
Der Aufruf `bash windows/installer/build-audio.sh` auf macOS mit Python 3 baut die beiden
Windows-Encoderwerkzeuge mit LLVM-MinGW. Übertrage das erzeugte Verzeichnis
`build/windows-audio` einschließlich der Lizenzen auf den Windows-Baurechner.
[Die Prüfsummen](audio.json) und [Drittanbieterhinweise](THIRD_PARTY.md) gehören zum Paket.

## Signaturen und Selbstupdate

Der lokale Bau verwendet ein projektspezifisches Codesignaturzertifikat in
`Cert:\LocalMachine\My`. Der private Schlüssel bleibt im Windows-Zertifikatsspeicher.
Das Setup installiert kein Stammzertifikat. Für eigene Testausgaben verwende ein
eigenes Testzertifikat und `-TestInstall`. Dieser Schalter trennt die App-ID und lässt
Startmenü-, Datei- und Protokollregistrierungen aus.

```powershell
.\windows\release.ps1 -Bundle build\player -NativeDirectory build\native -Output build\setup -Iscc $iscc -Thumbprint $fingerprint -TestInstall
```

`$iscc` ist der Pfad zu `ISCC.exe`. `$fingerprint` bezeichnet den öffentlichen
Fingerabdruck des Zertifikats. Der Aufruf ohne `-TestInstall` verlangt den hinterlegten
Herausgeber, die Projektversion und denselben öffentlichen Ed25519-Schlüssel wie
macOS und Linux. Er signiert Starter, GUI, Engine, CLI, Prüfprogramm, Deinstaller und
Setup. Der lokale Bau veröffentlicht keine Dateien.

### Quellarchive für veröffentlichte Setups

Das Setup derselben Version zusammen mit `*-windows-x64-sources.zip` und
`*-windows-x64-sources.zip.sha256` hochladen. Der Appcast-Workflow prüft,
ob das Archiv zum signierten Setup passt. Der lokale Testbau mit
`-TestInstall` arbeitet ohne Quellen-Cache.

Der folgende Aufruf mit dem Python aus dem bereitgestellten Bundle zeigt
die benötigten Versionen und Bezugsorte.

```powershell
& .\build\player\python\python.exe -B -X utf8 windows/source-bundle.py plan
```

Die unveränderten Quellarchive in einem Verzeichnis sammeln. FFmpeg aus
`build/windows-sources/ffmpeg/` übernehmen. Für FFmpeg prüft der
Paketbau den in `audio-sources.json` festgelegten Hash. Für die anderen
Archive im Plan eine JSON-Datei mit den dort genannten Komponenten als
Schlüssel erstellen. Jedes Objekt darunter enthält `file` (Dateiname
im Cache), `version`, `url` (Bezugsadresse für die genaue Version) und
`sha256` (64 Kleinbuchstaben/Ziffern). Mit den Original-Metadaten des
Herstellers abgleichen. Für PyPI-Pakete im jeweiligen PyPI-Release die
`Source Distribution` mit deren `files.pythonhosted.org`-Adresse und
SHA-256 verwenden. Der Plan zeigt dafür den erwarteten Dateinamen.

```powershell
.\windows\release.ps1 -Bundle build\player -NativeDirectory build\native `
    -Output build\setup -Iscc $iscc -Thumbprint $fingerprint `
    -SourceCache inputs\windows-sources -SourceLock inputs\windows-source-lock.json
```

Der Paketbau gleicht unter anderem Wheel-Versionen, Lizenztexte und
FFmpeg-Prüfsummen mit dem Bundle ab. Das [Quellarchiv](SOURCES.md) enthält
die Bauanleitungen und ein Manifest mit den Quellen- und Setup-Prüfsummen.

### Updates

**Hilfe → Nach Updates suchen** prüft das signierte Manifest `windows/stable.json`.
Automatische Prüfungen erfolgen höchstens einmal täglich und sind abschaltbar.
Bei einer Veröffentlichung signiert der geschützte Workflow die exakten Manifestbytes
mit dem bestehenden Sparkle-Schlüssel. Der Client prüft Signatur, Plattform, Architektur,
Kanal, Version, Downloadziel, Dateigröße, SHA-256 und Authenticode-Herausgeber.
Er lädt das vollständige Setup erst nach Zustimmung. Der private Updateschlüssel
gehört weder ins Paket noch auf den Windows-Baurechner.

Das Setup startet einen Selbsttest in einem temporären Profil. Eine neue Version wird
in einem eigenen Verzeichnis vorbereitet. Beim nächsten Start wartet der Starter auf
Fenster, lesbare Einstellungen und die Bereitschaft der Engine. Bei einem frühen
Fehler startet er die vorherige Version und merkt sich die fehlerhafte Versionsnummer.
Beim ersten Installieren gibt es noch keine Vorgängerversion. Eine laufende, zu spät
antwortende App wird nicht zwangsweise beendet.

## Prüfungen und Grenzen

- `windows/test.ps1` prüft mit eingeschränktem Suchpfad CLI, Windows-Engine, Export,
  Desktop-Bedienung, Updates und Layout. `-LargeLibrary` verwendet 50.001 synthetische
  Titel. `-Soak` ergänzt eine Stunde Wiedergabe mit Scans, Suche, Export und Mini-Player.
  Die Messung leerer Puffer kann eine Hörprobe nicht ersetzen.
- `windows/tests/feed.py --setup <Pfad>` prüft Manifest und Kanalübernahme mit einem
  flüchtigen Testschlüssel. `windows/tests/collection.py <Engine> <Ausgabe.json>`
  erzeugt eine Testsammlung. Übertrage nur die JSON-Datei und importiere sie mit
  `--source <Eingabe.json>` in die nächste Engine.
- Für `windows/tests/upgrade.py` zwei signierte Test-Setups mit aufsteigender Version
  bauen. Installiere das ältere in einen leeren Ordner `installed` unter dem aktuellen
  Arbeitsverzeichnis. Starte das Skript mit dem neueren Test-Setup als Argument,
  `--initial <Version>` und einem neuen Testprofil über `--profile <Pfad>`. Es simuliert
  Unterbrechungen in der Zustandsdatei und einen fehlerhaften Erststart. Anschließend
  prüft `windows/tests/instances.py` mit der Testinstallation wiederholte Doppelstarts,
  die Beschränkung der Startargumente und einen ausbleibenden Empfangsnachweis.
- Die Windows-Tests mit echter Audioausgabe benötigen ein Standardgerät. Die
  automatisierten Layouttests verwenden einen virtuellen Qt-Bildschirm. Vor Freigabe
  auf einem zweiten sauberen Windows-System Installation, Explorer, Taskleiste,
  Monitorwechsel, Kontrastdesigns und Sprachausgabe prüfen. An der Hardware zusätzlich
  Ton, Medientasten, USB, Bluetooth, Kopfhörer und Standby testen.
