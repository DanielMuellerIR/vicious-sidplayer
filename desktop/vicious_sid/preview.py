"""Unabhängige Explorer-Vorschau ohne Einträge im persönlichen Profil."""

from pathlib import Path
from PySide6.QtCore import Qt, QTimer
from PySide6.QtGui import QIcon
from PySide6.QtWidgets import QApplication, QDialog, QLabel, QPushButton, QVBoxLayout

from .localization import tr
from .theme import apply_theme


class Preview(QDialog):
    def __init__(self, engine, resources):
        super().__init__()
        self.engine = engine
        self.setWindowIcon(QIcon(str(resources / "AppIcon.png")))
        self.setWindowTitle(tr("SID-Vorschau"))
        app = QApplication.instance()
        apply_theme(app, app.styleHints().colorScheme() == Qt.ColorScheme.Dark)
        self.setMinimumWidth(420)
        layout = QVBoxLayout(self)
        layout.setContentsMargins(22, 18, 22, 18)
        self.title = QLabel()
        self.details = QLabel()
        self.status = QLabel()
        for label in [self.title, self.details, self.status]:
            label.setWordWrap(True)
            label.setTextFormat(Qt.TextFormat.PlainText)
            layout.addWidget(label)
        font = self.title.font()
        font.setBold(True)
        font.setPointSize(15)
        self.title.setFont(font)
        self.toggle = QPushButton(tr("Abspielen"))
        self.toggle.clicked.connect(lambda: engine.send("toggle"))
        layout.addWidget(self.toggle)
        close = QPushButton(tr("Schließen"))
        close.clicked.connect(self.close)
        layout.addWidget(close)
        self.timeout = QTimer(self)
        self.timeout.setSingleShot(True)
        self.timeout.timeout.connect(self.close)
        self.error = ""
        engine.include_visuals = False
        engine.stateChanged.connect(self.refresh)
        engine.failed.connect(self.failed)

    def open_files(self, paths):
        if len(paths) != 1:
            return
        path = Path(paths[0])
        if path.suffix.lower() != ".sid" or not path.is_file():
            return
        self.error = ""
        self.title.setText(path.stem)
        self.details.clear()
        self.status.clear()
        self.engine.send("stop")
        self.engine.send("open", paths=[str(path)])
        self.timeout.start(30000)

    def failed(self, reason):
        self.error = reason
        self.status.setText(reason)

    def refresh(self, state):
        if self.error:
            return
        if state.get("title"):
            self.title.setText(state["title"])
        self.details.setText("\n".join(filter(None, (state.get("composer"), state.get("info")))))
        self.toggle.setText(tr("Pausieren") if state.get("state") == "Playing" else tr("Abspielen"))
        self.status.setText(f"{int(state.get('elapsed', 0))} s · {state.get('clockLabel', '')}")
