#!/usr/bin/env python3
"""Geöffneter Exportdialog und gestückelte Übergabe an ältere Linux-Instanzen."""

from unittest.mock import patch

from PySide6.QtWidgets import QApplication, QWidget

from vicious_sid import app as desktop
from vicious_sid.dialogs import ExportDialog


class Window(QWidget):
    def __init__(self):
        super().__init__()
        self.state = {"loopA": 1.0, "loopB": 2.0}
        self.commands = []

    def send(self, operation, **values):
        self.commands.append((operation, values))


def export_item(identifier, chips):
    return {
        "id": identifier,
        "title": identifier,
        "duration": "0:01",
        "channels": 2,
        "filename": identifier + ".wav",
        "activeChips": chips,
    }


def check_export():
    window = Window()
    dialog = ExportDialog(window)

    def update(items, *, preparing=False, has_slice=False, markers=True):
        dialog.refresh(
            {
                "loopA": 1.0 if markers else None,
                "loopB": 2.0 if markers else None,
                "export": {
                    "state": "preparing" if preparing else "ready",
                    "items": items,
                    "selected": [item["id"] for item in items],
                    "canExport": bool(items),
                    "isUsingSlice": has_slice,
                },
            }
        )

    update([export_item("A", [0, 1])])
    dialog.mix.setCurrentIndex(5)
    assert dialog.mix.currentData() == "channel"
    dialog.scope.setCurrentIndex(1)
    assert not dialog.mix.isEnabled()
    update([], preparing=True)
    update([export_item("A", [0, 1]), export_item("B", [0, 1])])
    assert dialog.mix.currentIndex() == 5 and dialog.mix.isEnabled()
    update([export_item("A", [0, 1]), export_item("B", [0])])
    assert dialog.mix.currentIndex() == 0

    dialog.slice.click()
    assert window.commands[-1] == ("exportSlice", {})
    count = len(window.commands)
    update([export_item("A", [0, 1])], has_slice=True, markers=False)
    assert dialog.slice.isChecked() and dialog.slice.isEnabled()
    assert len(window.commands) == count
    dialog.slice.click()
    assert window.commands[-1] == ("exportDuration", {"value": ""})
    update([export_item("A", [0, 1])], markers=False)
    assert not dialog.slice.isChecked() and not dialog.slice.isEnabled()


class PartialSocket:
    def __init__(self, chunks):
        self.chunks = iter(chunks)
        self.waits = []
        self.pending = 0

    def connectToServer(self, name):
        assert name == "legacy"

    def waitForConnected(self, milliseconds):
        return True

    def write(self, packet):
        assert packet.endswith(b"\n")
        self.pending = len(packet)
        return len(packet)

    def bytesToWrite(self):
        return self.pending

    def waitForBytesWritten(self, milliseconds):
        self.waits.append(milliseconds)
        chunk = next(self.chunks)
        self.pending = max(0, self.pending - chunk)
        return chunk > 0

    def disconnectFromServer(self):
        pass


def check_legacy():
    sock = PartialSocket([2, 100])
    with patch.object(desktop, "QLocalSocket", return_value=sock):
        with patch.object(desktop.time, "monotonic", side_effect=[10, 10.1, 10.6]):
            assert desktop.forward_legacy("legacy", ["test.sid"])
        assert len(sock.waits) == 2 and sock.waits[0] > sock.waits[1]

    sock = PartialSocket([1])
    with patch.object(desktop, "QLocalSocket", return_value=sock):
        with patch.object(desktop.time, "monotonic", side_effect=[10, 10.1, 11.1]):
            assert not desktop.forward_legacy("legacy", ["test.sid"])
        assert len(sock.waits) == 1


if __name__ == "__main__":
    app = QApplication([])
    check_export()
    check_legacy()
    print("Einzelstimme, A/B-Ausschnitt und Linux-Dateiübergabe geprüft.")
