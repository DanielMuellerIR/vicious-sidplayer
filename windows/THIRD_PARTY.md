# Drittanbieterhinweise für Windows

## Laufzeiten

Der Windows-Player nutzt den Swift-Core und die Vektorsymbole dieses Projekts.
Die Herkunft von jsSID 0.9.1 und seine WTFPL-Lizenz stehen in der Projektlizenz.
Die Anpassungen an WASAPI stammen aus Savage Mod Player (Daniel Müller, WTFPL).
Der Starter, die Installationslogik und Teile des Paketbaus basieren auf Mucke Baby
(Daniel Müller, MIT). Die Lizenz liegt als LICENSE-MIT.txt bei.

Python ist im Ordner python einschließlich LICENSE.txt eingebettet. Die originalen
Wheel-Metadaten enthalten die jeweiligen Lizenztexte von PySide6, Shiboken,
cryptography, cffi und pycparser. Qt und PySide bleiben als dynamische Bibliotheken
austauschbar. Die Bezugsquellen stehen in `windows/python.json` im Quellcode. Das Paket
verwendet Python 3.13.12, PySide6 Essentials und Shiboken 6.12.0,
cryptography 50.0.2, cffi 2.1.1 und pycparser 3.12.
Die Quellen für Version 6.12.0 stehen im [Qt-Archiv](https://download.qt.io/archive/qt/6.12/6.12.0/single/)
und im [Repository von PySide und Shiboken](https://code.qt.io/cgit/pyside/pyside-setup.git/tree/?h=v6.12.0).
Der Text zur Swift-Laufzeit und die Hinweise zur Microsoft-Visual-C++-Laufzeit
liegen in `licenses/`.

FFmpeg und FFprobe werden als getrennte Programme verwendet. Der Build deaktiviert
Netzwerkzugriff, GPL- und Nonfree-Komponenten. `windows/audio-sources.json`
enthält den genauen Quellstand, die Bezugsadresse und die Prüfsumme.
`windows/installer/build-audio.sh` enthält den Bauaufruf.
Die Lizenztexte liegen unter `licenses/audio/`. Sie umfassen den FFmpeg-Text zur
LGPL 2.1 sowie die Hinweise für LLVM-MinGW und zugehörige Laufzeitteile.
`windows/audio.json` verzeichnet die Programme und Lizenzdateien samt
Prüfsummen.

Das Quellarchiv neben dem x64-Setup derselben Version enthält Originalquellen,
die Bauanleitungen und ein Manifest mit der Prüfsumme des zugehörigen Setups.
[Inhalt und Nachbau](https://github.com/DanielMuellerIR/vicious-sidplayer/blob/main/windows/SOURCES.md)

## Geist und Geist Mono

Die Desktop-App enthält unveränderte, statische OpenType-Schriften aus
[Geist 1.10.0](https://github.com/vercel/geist-font/releases/tag/v1.10.0)
unter der SIL Open Font License 1.1. Die Lizenz liegt im Paket unter
`app/vicious_sid/assets/fonts/OFL.txt`, die Quellen und Prüfsummen in
`SOURCE.json` im selben Ordner.
