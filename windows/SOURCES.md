# Quellarchive zu Vicious SID Player für Windows

Das x64-Setup, `ViciousSIDPlayer-<Version>-windows-x64-sources.zip` und
`ViciousSIDPlayer-<Version>-windows-x64-sources.zip.sha256` gehören zusammen.
`source-manifest.json` nennt den Projekt-Tag und bindet das Quellarchiv über
Dateiname und SHA-256 an das signierte Setup. Es verzeichnet die enthaltenen
Dateien mit Prüfsummen und die Bezugsorte der Originalquellen.
Unter `runtime_files` stehen die mitgelieferten DLLs und Python-Erweiterungen
mit ihren Prüfsummen.

Unter `upstream/` liegen FFmpeg in der exakten Revision des Encoder-Builds,
die Qt-Module Qt Base, Qt SVG und Qt Translations in der mitgelieferten
Version, PySide und Shiboken aus demselben PySide-Setup-Quellstand, CPython
sowie die Quellen der Python-Pakete cryptography, cffi und pycparser.
Die OpenSSL-Versionen aus CPython und cryptography werden am
Paket-Python ermittelt. Das Archiv führt ihre Quellen auf. Gleiche
Versionen verwenden dasselbe Quellarchiv. `licenses/` enthält die
mitgelieferten Lizenztexte einschließlich der Texte aus den Wheels.
Für die unveränderten Geist-Schriften stehen Herkunft und Prüfsummen in
`fonts/SOURCE.json`.

## FFmpeg nachbauen

Den im Manifest verlinkten Projekt-Tag auschecken. Den FFmpeg-Tarball ohne
Umbenennen nach `build/windows-sources/ffmpeg/` kopieren. Die Version und
Prüfsumme der LLVM-MinGW-Toolchain stehen in
`windows/audio-sources.json`. Die Anleitung des dort angegebenen
LLVM-MinGW-Quellstands beschreibt, wie diese Toolchain gebaut wird.

Den Encoder-Build unter macOS aus dem Projektverzeichnis starten.

```bash
bash windows/installer/build-audio.sh
```

Das Skript prüft beide Archive, verwendet die in ihm aufgeführten
`configure`-Optionen und erzeugt `ffmpeg.exe`, `ffprobe.exe` sowie die
Lizenztexte in `build/windows-audio/`. Der Windows-Paketbau prüft sie
gegen `windows/audio.json`.

## Qt, PySide und die Anwendung nachbauen

Zum Bau der austauschbaren Qt-DLLs die Anleitungen der enthaltenen
Qt-Module für Windows x64 verwenden. PySide und Shiboken mit dieser
Qt-Version anhand der Anleitungen im PySide-Quellarchiv bauen. Das
Paket nutzt die Widgets-, Netzwerk- und SVG-Module und die dazugehörigen
Plugins. `windows/python.json` verzeichnet die SHA-256-Werte der
offiziellen x64-Wheels und der eingebetteten CPython-Distribution.
Die offizielle Windows-Bauanleitung für CPython liegt im Quellarchiv
unter `PCbuild/`. Die Python-Quelldistributionen enthalten ihre
eigenen Build-Metadaten. Die Wheels stammen von den jeweiligen Upstream-Projekten
und benötigen deren Toolchains und Optionen für einen bytegleichen Neubau.

Den Projekt-Tag auschecken und der Windows-Anleitung unter
`windows/README.md` dieses Stands folgen. `windows/build.ps1`
und `windows/native.ps1` bauen Swift-Anwendung und Windows-Starter,
`windows/stage.ps1` stellt Engine, Qt-Oberfläche und die mitgelieferten
Laufzeiten zusammen. Swift und die Microsoft-Visual-C++-Laufzeit stammen
aus den in der Bauanleitung genannten SDKs. Der Paketbau vergleicht
die zugehörigen Lizenztexte. Die Projektanpassungen an Launcher,
Installer und Audio-Ausgabe stehen im Projekt-Tag.
