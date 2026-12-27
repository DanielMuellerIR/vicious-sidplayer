# Windows-Laufzeiten

Der Windows-Player nutzt den Swift-Core und die Vektorsymbole dieses Projekts.
Die Herkunft von jsSID 0.9.1 und seine WTFPL-Lizenz stehen in der Projektlizenz.
Die Anpassungen an WASAPI stammen aus Savage Mod Player (Daniel Müller, WTFPL).
Der Starter, die Installationslogik und Teile des Paketbaus basieren auf Mucke Baby
(Daniel Müller, MIT). Die Lizenz liegt als LICENSE-MIT.txt bei.

Python ist im Ordner python einschließlich LICENSE.txt eingebettet. Die originalen
Wheel-Metadaten enthalten die jeweiligen Lizenztexte von PySide6, Shiboken,
cryptography, cffi und pycparser. Qt und PySide bleiben als dynamische Bibliotheken
austauschbar. Die verwendeten Versionen und Bezugsquellen nennt windows/python.json.
Die Qt-Quellen gibt es im [Qt-Archiv](https://download.qt.io/archive/qt/),
die [Python-Bindings bei Qt](https://code.qt.io/cgit/pyside/pyside-setup.git/).
Die Swift-Lizenz und die Bedingungen für die Microsoft-Laufzeit liegen bei.

FFmpeg und FFprobe werden als getrennte Programme verwendet. Der Build deaktiviert
Netzwerkzugriff, GPL- und Nonfree-Komponenten. Das Skript windows/installer/build-audio.sh
enthält den genauen Quellstand, die Bezugsadresse, die Prüfsumme und den Bauaufruf.
Die Lizenztexte liegen unter licenses/audio.
