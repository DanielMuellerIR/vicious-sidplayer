#!/usr/bin/env python3
"""Update-Dialog im echten Qt-Lauf; GitHub-Antworten bleiben eigene Fixtures."""

import argparse
from io import BytesIO
from pathlib import Path
import tempfile
import time
from unittest.mock import Mock, patch
from PySide6.QtCore import Qt
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication
from vicious_sid.bridge import Engine
from vicious_sid.window import PlayerWindow
from vicious_sid.dialogs import SettingsDialog
from vicious_sid.localization import LANGUAGE
from vicious_sid.update import WindowsUpdater
from fixtures import write_sid

parser = argparse.ArgumentParser()
parser.add_argument("app", type=Path)
parser.add_argument("evidence", type=Path)
args = parser.parse_args()
args.evidence.mkdir(parents=True, exist_ok=True)
app = QApplication([])
app.setStyle("Fusion")
calls = []


class FixtureUpdater:
    def __init__(self, bundle, cancel=None, progress=None):
        self.cancel = cancel
        self.progress = progress

    def check(self):
        time.sleep(0.05)
        return dict(
            version="9.0.0",
            sha256="0" * 64,
            notes="Reference update\n<b>This remains plain text</b>",
        )

    def install(self, ticket):
        assert ticket["version"] == "9.0.0"
        calls.append("install")
        self.progress(10, 100)
        time.sleep(0.1)
        return ticket["version"]


def wait(condition, title):
    end = time.monotonic() + 10
    while time.monotonic() < end:
        QTest.qWait(10)
        if condition():
            return
    raise AssertionError(title)


with tempfile.TemporaryDirectory(prefix="vicious-update-gui-") as temporary:
    root = Path(temporary)
    music = root / "Music"
    write_sid(music / "Reference.sid")
    engine = Engine(
        args.app / "bin/vicious-sid-desktop-engine",
        ["--support-dir", str(root / "Support"), "--root", str(music)],
    )
    window = PlayerWindow(engine, args.app / "resources", "1.9.55")
    window.show()
    try:
        wait(lambda: window.state.get("state") == "Playing", "Autoplay")
        window.change_setting("automaticUpdates", False)
        german = LANGUAGE == "de"
        check_action = "Nach Updates suchen …" if german else "Check for Updates …"
        action = next(
            action
            for action in window.menuBar().actions()[-1].menu().actions()
            if action.text() == check_action
        )
        response = BytesIO()
        response.headers = {"Content-Length": "xyz"}
        opener = Mock()
        opener.open.return_value = response
        with (
            patch("vicious_sid.update.urllib.request.build_opener", return_value=opener),
            patch.object(WindowsUpdater, "installation", return_value=root),
        ):
            action.trigger()
            dialog = window.updates.dialog
            wait(lambda: not dialog.busy, "Updateprüfung mit ungültigem Content-Length")
            assert dialog.isVisible()
            expected = (
                "Der Update-Server hat eine ungültige Download-Größe angegeben."
                if german
                else "The update server reported an invalid download size."
            )
            assert dialog.status.text() == expected
            assert not dialog.install_button.isEnabled()
            assert window.state["state"] == "Playing"
            opener.open.assert_called_once()

        with patch("vicious_sid.update_dialog.Updater", FixtureUpdater):
            action.trigger()
            wait(lambda: not dialog.busy, "Updateprüfung")
            assert dialog.isVisible() and dialog.ticket["version"] == "9.0.0"
            assert not calls, "Prüfung hat ungefragt installiert"
            assert dialog.notes.textFormat() == Qt.TextFormat.PlainText
            for theme in ("light", "dark"):
                window.change_setting("theme", theme)
                window.apply_appearance()
                QTest.qWait(50)
                dialog.grab().save(str(args.evidence / f"update-{theme}.png"))
            QTest.mouseClick(dialog.install_button, Qt.MouseButton.LeftButton)
            wait(lambda: not dialog.busy, "Installation")
            next_start = "nächsten Start" if german else "next time"
            assert calls == ["install"] and next_start in dialog.status.text()
            assert window.isVisible() and window.state["state"] == "Playing"
            dialog.close()
            settings = SettingsDialog(window)
            settings.resize(480, 560)
            settings.show()
            QTest.qWait(50)
            settings.grab().save(str(args.evidence / "update-settings.png"))
            settings.close()
            action.trigger()
            window.close()
            wait(lambda: not window.isVisible(), "Beenden während Updateprüfung")
        print(
            "Fehlerhafter Content-Length, Updateprüfung, Klartext, explizite Installation, Wiedergabe und Beenden während Prüfung bestanden."
        )
    finally:
        if window.updates.dialog and window.updates.dialog.busy:
            window.updates.dialog.cancel()
            wait(lambda: not window.updates.dialog.busy, "Update-Thread beenden")
        window.close()
        engine.close()
