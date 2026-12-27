from __future__ import annotations

import time
from typing import TYPE_CHECKING

from PySide6.QtCore import QObject, QTimer

from .update_dialog import UpdateDialog

if TYPE_CHECKING:
    from .window import PlayerWindow


class UpdateChecks(QObject):
    def __init__(self, window: PlayerWindow) -> None:
        super().__init__(window)
        self.window = window
        self.dialog: UpdateDialog | None = None
        self.timer = QTimer(self)
        self.timer.setInterval(24 * 60 * 60 * 1000)
        self.timer.timeout.connect(self.check_automatically)
        self.timer.start()

    def schedule_initial_check(self) -> None:
        QTimer.singleShot(3000, self.check_automatically)

    def check(self) -> None:
        if self.dialog is None:
            self.dialog = UpdateDialog(self.window)
        self.dialog.check()

    def check_automatically(self) -> None:
        from .update import Updater, UpdateError

        if (
            self.window.shutting_down
            or not self.window.settings.get("automaticUpdates", True)
            or time.time() - self.window.settings.get("lastUpdateCheck", 0) < 86400
        ):
            return
        try:
            Updater(self.window.resources.parent).installation()
        except (OSError, UpdateError):
            return
        self.window.change_setting("lastUpdateCheck", time.time())
        if self.dialog is None:
            self.dialog = UpdateDialog(self.window)
        self.dialog.check(automatic=True)
