from __future__ import annotations

from collections.abc import Callable
from typing import TYPE_CHECKING

from PySide6.QtGui import QAction, QKeySequence
from PySide6.QtWidgets import QMenu, QMessageBox

from .localization import tr

if TYPE_CHECKING:
    from .window import PlayerWindow


def build_menus(window: PlayerWindow) -> None:
    menu = window.menuBar()
    file = menu.addMenu(tr("Datei"))
    playback = menu.addMenu(tr("Wiedergabe"))
    view = menu.addMenu(tr("Darstellung"))
    help_menu = menu.addMenu(tr("Hilfe"))

    def action(
        target: QMenu, title: str, callback: Callable[..., object], shortcut: str | None = None
    ) -> None:
        item = QAction(title, window)
        item.triggered.connect(callback)
        if shortcut:
            item.setShortcut(QKeySequence(shortcut))
        target.addAction(item)

    action(file, tr("Öffnen …"), window.open_files, "Ctrl+O")
    action(file, tr("Ordner öffnen …"), window.open_folder, "Ctrl+Shift+O")
    action(file, tr("Audio exportieren …"), window.show_export, "Ctrl+E")
    file.addSeparator()
    action(file, tr("Einstellungen …"), window.show_settings, "Ctrl+,")
    action(file, tr("Sammlungsdaten …"), window.show_collection)
    action(file, tr("Beenden"), window.close, "Ctrl+Q")
    action(playback, tr("Wiedergabe / Pause"), lambda: window.send("toggle"), "Space")
    action(playback, tr("Stopp"), lambda: window.send("stop"), "Ctrl+.")
    action(playback, tr("Nächster Titel"), lambda: window.send("next"), "Ctrl+Right")
    action(playback, tr("Vorheriger Titel"), lambda: window.send("previous"), "Ctrl+Left")
    action(playback, tr("Wiedergabeoptionen …"), window.show_playback)
    action(view, "Mini-Player", window.toggle_mini, "Ctrl+M")
    action(view, tr("Hell / Dunkel"), window.toggle_theme, "Ctrl+T")
    action(view, tr("Bibliothek abgleichen"), lambda: window.send("rescan"), "F5")
    action(view, tr("Suchen"), window.sidebar.focus_search, "Ctrl+F")
    action(help_menu, tr("Nach Updates suchen …"), window.updates.check)
    action(
        help_menu,
        tr("Über Vicious SID Player"),
        lambda: QMessageBox.about(
            window,
            "Vicious SID Player",
            "\n".join(
                [
                    f"Vicious SID Player {window.version}",
                    "",
                    tr("Entwickelt von Daniel Müller."),
                    tr("SID-/6502-Emulation aus jsSID 0.9.1 von Hermit (Mihály Horváth)."),
                    tr("Projektcode: WTFPL."),
                    tr("Qt / PySide6: LGPLv3; Lizenztexte liegen bei."),
                ]
            ),
        ),
    )
