from __future__ import annotations

from collections.abc import Callable
from typing import TYPE_CHECKING

from PySide6.QtGui import QAction, QKeySequence
from PySide6.QtWidgets import QMenu, QMessageBox

if TYPE_CHECKING:
    from .window import PlayerWindow


def build_menus(window: PlayerWindow) -> None:
    menu = window.menuBar()
    file = menu.addMenu("Datei")
    playback = menu.addMenu("Wiedergabe")
    view = menu.addMenu("Darstellung")
    help_menu = menu.addMenu("Hilfe")

    def action(
        target: QMenu, title: str, callback: Callable[..., object], shortcut: str | None = None
    ) -> None:
        item = QAction(title, window)
        item.triggered.connect(callback)
        if shortcut:
            item.setShortcut(QKeySequence(shortcut))
        target.addAction(item)

    action(file, "Öffnen …", window.open_files, "Ctrl+O")
    action(file, "Ordner öffnen …", window.open_folder, "Ctrl+Shift+O")
    action(file, "Audio exportieren …", window.show_export, "Ctrl+E")
    file.addSeparator()
    action(file, "Einstellungen …", window.show_settings, "Ctrl+,")
    action(file, "Sammlungsdaten …", window.show_collection)
    action(file, "Beenden", window.close, "Ctrl+Q")
    action(playback, "Wiedergabe / Pause", lambda: window.send("toggle"), "Space")
    action(playback, "Stopp", lambda: window.send("stop"), "Ctrl+.")
    action(playback, "Nächster Titel", lambda: window.send("next"), "Ctrl+Right")
    action(playback, "Vorheriger Titel", lambda: window.send("previous"), "Ctrl+Left")
    action(playback, "Wiedergabeoptionen …", window.show_playback)
    action(view, "Mini-Player", window.toggle_mini, "Ctrl+M")
    action(view, "Hell / Dunkel", window.toggle_theme, "Ctrl+T")
    action(view, "Bibliothek abgleichen", lambda: window.send("rescan"), "F5")
    action(view, "Suchen", window.sidebar.focus_search, "Ctrl+F")
    action(help_menu, "Nach Updates suchen …", window.updates.check)
    action(
        help_menu,
        "Über Vicious SID Player",
        lambda: QMessageBox.about(
            window,
            "Vicious SID Player",
            f"Vicious SID Player {window.version}\n\nEntwickelt von Daniel Müller.\nSID-/6502-Emulation aus jsSID 0.9.1 von Hermit (Mihály Horváth).\nProjektcode: WTFPL.\nQt / PySide6: LGPLv3; Lizenztexte liegen bei.",
        ),
    )
