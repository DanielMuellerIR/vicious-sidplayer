from pathlib import Path
from typing import Any

from PySide6.QtCore import QEvent, QSize, Qt
from PySide6.QtGui import QCloseEvent, QDragEnterEvent, QDropEvent, QIcon
from PySide6.QtWidgets import (
    QApplication,
    QDialog,
    QFileDialog,
    QMainWindow,
    QSplitter,
    QStackedWidget,
)

from .localization import tr
from .bridge import Engine
from .sidebar import Sidebar
from .snapshot import Snapshot
from .theme import apply_theme
from .transport import MiniPlayer, TransportPanel
from .widgets import icon
from .window_menu import build_menus
from .window_updates import UpdateChecks


class PlayerWindow(QMainWindow):
    def __init__(self, engine: Engine, resources: Path, version: str) -> None:
        super().__init__()
        self.engine = engine
        self.resources = Path(resources)
        self.version = version
        self.state: Snapshot = {}
        self.settings = {}
        self.colors = apply_theme(QApplication.instance(), False)
        self.mini = False
        self.full_size = QSize(1200, 700)
        self.full_geometry = None
        self.full_focus = None
        self.dialogs = []
        self.shutting_down = False
        self.close_after_update = False
        self.setWindowTitle("Vicious SID Player")
        self.setWindowIcon(QIcon(str(self.resources / "AppIcon.png")))
        self.setMinimumSize(800, 560)
        self.resize(self.full_size)
        self.setAcceptDrops(True)
        self.stack = QStackedWidget()
        self.setCentralWidget(self.stack)
        self.splitter = QSplitter(Qt.Orientation.Horizontal)
        self.splitter.setHandleWidth(1)
        self.stack.addWidget(self.splitter)
        self.sidebar = Sidebar(self)
        self.splitter.addWidget(self.sidebar)
        self.transport = TransportPanel(self)
        self.transport.setMinimumWidth(560)
        self.splitter.addWidget(self.transport)
        self.analysis = self.transport.analysis
        self.mini_player = MiniPlayer(self)
        self.stack.addWidget(self.mini_player)
        self.updates = UpdateChecks(self)
        build_menus(self)
        self.splitter.setSizes([240, 960])
        self.splitter.setStretchFactor(0, 0)
        self.splitter.setStretchFactor(1, 1)
        self.splitter.setChildrenCollapsible(False)
        self.engine.stateChanged.connect(self.refresh)
        self.engine.libraryChanged.connect(self.sidebar.refresh_library)
        self.engine.ready.connect(self.ready)
        self.engine.failed.connect(self.sidebar.show_error)
        self.apply_appearance()

    @property
    def total(self) -> int:
        return self.sidebar.total

    def send(self, op: str, **values: Any) -> None:
        self.engine.send(op, **values)

    def ready(self, message: dict[str, Any]) -> None:
        self.settings = message.get("settings", {})
        self.settings["root"] = message["root"]
        self.transport.auto_next.blockSignals(True)
        self.transport.auto_next.setChecked(self.settings.get("autoNext", True))
        self.transport.auto_next.blockSignals(False)
        self.apply_appearance()
        if self.settings.get("mini", False):
            self.toggle_mini()
        if isinstance(self.settings.get("sidebarWidth"), int):
            self.splitter.setSizes(
                [
                    self.settings["sidebarWidth"],
                    max(560, self.width() - self.settings["sidebarWidth"]),
                ]
            )
        self.send("snapshot")
        self.updates.schedule_initial_check()

    def apply_appearance(self) -> None:
        mode = self.settings.get("theme", "auto")
        dark = (
            mode == "dark"
            or mode == "auto"
            and QApplication.styleHints().colorScheme() == Qt.ColorScheme.Dark
        )
        self.colors = apply_theme(QApplication.instance(), dark)
        self.dark = dark
        self.setStyleSheet(f"QWidget#separator {{background:{self.colors['border']};}}")
        for index, name in enumerate(["music-list", "list-box", "queue", "history"]):
            self.sidebar.tabs.group.button(index).setIcon(icon(name, self.colors["text"], 15))
        self.sidebar.collection.setIcon(icon("exchange", self.colors["secondary"], 13))
        self.transport.options.setIcon(icon("settings", self.colors["text"], 16))
        self.sidebar.track_view.viewport().update()
        self.analysis.refresh()

    def refresh(self, state: Snapshot) -> None:
        old_state = self.state
        self.state = state
        self.transport.refresh(state)
        self.mini_player.refresh(state, self.transport.transport_buttons["play"].icon())
        self.sidebar.refresh(state, old_state)
        self.analysis.refresh()
        for dialog in self.dialogs[:]:
            if dialog.isVisible() and hasattr(dialog, "refresh"):
                dialog.refresh(state)

    def subtune(self, offset: int) -> None:
        self.send(
            "subtune",
            value=(self.state.get("subtune", 0) + offset) % self.state.get("subtunes", 1),
        )

    def skip(self, seconds: float) -> None:
        self.send("seek", seconds=max(0, self.state.get("elapsed", 0) + seconds))

    def change_setting(self, name: str, value: Any) -> None:
        self.settings[name] = value
        self.send("settings", values={name: value})
        if name == "scopeQuality":
            self.analysis.scope.refresh()

    def toggle_shuffle(self) -> None:
        self.change_setting("shuffle", not self.settings.get("shuffle", False))

    def toggle_theme(self) -> None:
        self.change_setting("theme", "light" if self.dark else "dark")
        self.apply_appearance()

    def toggle_mini(self) -> None:
        if self.mini:
            self.mini = False
            self.setMaximumSize(16777215, 16777215)
            self.setMinimumSize(800, 560)
            self.stack.setCurrentIndex(0)
            self.menuBar().show()
            if self.full_geometry is not None:
                self.restoreGeometry(self.full_geometry)
            else:
                self.resize(self.full_size)
            if self.full_focus is not None:
                from shiboken6 import isValid

                if isValid(self.full_focus) and self.full_focus.isVisible():
                    self.full_focus.setFocus()
                self.full_focus = None
        else:
            self.full_geometry = self.saveGeometry()
            self.full_size = self.size()
            self.full_focus = self.focusWidget()
            self.mini = True
            if self.isMaximized():
                self.showNormal()
            self.stack.setCurrentIndex(1)
            self.menuBar().hide()
            self.setMinimumSize(420, 64)
            self.setMaximumSize(760, 64)
            self.resize(560, 64)
            self.mini_player.play.setFocus()
        self.change_setting("mini", self.mini)
        self.analysis.scope.sync_activity()

    def open_files(self) -> None:
        paths, _ = QFileDialog.getOpenFileNames(
            self,
            tr("SID-Dateien öffnen"),
            self.settings.get("root", str(Path.home())),
            tr("SID-Musik (*.sid *.SID)"),
        )
        if paths:
            self.send("open", paths=paths)

    def open_folder(self) -> None:
        folder = QFileDialog.getExistingDirectory(
            self, tr("SID-Ordner öffnen"), self.settings.get("root", str(Path.home()))
        )
        if folder:
            self.send("open", paths=[folder])

    def dragEnterEvent(self, event: QDragEnterEvent) -> None:
        if event.mimeData().hasUrls():
            event.acceptProposedAction()

    def dropEvent(self, event: QDropEvent) -> None:
        paths = [url.toLocalFile() for url in event.mimeData().urls() if url.isLocalFile()]
        if paths:
            self.send("open", paths=paths)
            event.acceptProposedAction()

    def show_dialog(self, dialog: QDialog) -> None:
        self.dialogs = [existing for existing in self.dialogs if existing.isVisible()]
        self.dialogs.append(dialog)
        dialog.setAttribute(Qt.WidgetAttribute.WA_DeleteOnClose, True)
        dialog.destroyed.connect(
            lambda obj=None, d=dialog: self.dialogs.remove(d) if d in self.dialogs else None
        )
        dialog.show()

    def show_settings(self) -> None:
        from .dialogs import SettingsDialog

        self.show_dialog(SettingsDialog(self))

    def show_playback(self) -> None:
        from .dialogs import PlaybackDialog

        self.show_dialog(PlaybackDialog(self))

    def show_mix(self) -> None:
        from .dialogs import MixDialog

        self.show_dialog(MixDialog(self))

    def show_export(self) -> None:
        from .dialogs import ExportDialog

        for dialog in self.dialogs:
            if isinstance(dialog, ExportDialog) and dialog.isVisible():
                dialog.showNormal()
                dialog.raise_()
                dialog.activateWindow()
                return
        self.show_dialog(ExportDialog(self))

    def show_collection(self) -> None:
        from .dialogs import CollectionDialog

        self.show_dialog(CollectionDialog(self))

    def changeEvent(self, event: QEvent) -> None:
        if event.type() == QEvent.Type.WindowStateChange:
            self.analysis.scope.sync_activity()
        super().changeEvent(event)

    def closeEvent(self, event: QCloseEvent) -> None:
        if (dialog := self.updates.dialog) is not None and dialog.busy:
            self.close_after_update = True
            dialog.cancel()
            event.ignore()
            return
        if self.shutting_down:
            event.accept()
            return
        self.shutting_down = True
        self.send("settings", values={"sidebarWidth": self.splitter.sizes()[0]})
        self.engine.close()
        event.accept()
