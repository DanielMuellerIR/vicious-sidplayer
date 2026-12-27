import json
from typing import NoReturn
from PySide6.QtCore import QObject, QProcess, QProcessEnvironment, QTimer, Signal
from . import WINDOWS
from .localization import LANGUAGE
from .localization import tr
from .snapshot import Snapshot, merge_snapshot


def invalid_constant(value: str) -> NoReturn:
    raise ValueError(value)


class Engine(QObject):
    stateChanged = Signal(object)
    libraryChanged = Signal(dict)
    ready = Signal(dict)
    failed = Signal(str)

    def __init__(self, binary, arguments=(), parent=None):
        super().__init__(parent)
        self.process = QProcess(self)
        self.buffer = bytearray()
        self.stderr = bytearray()
        self.state: Snapshot = {}
        self.closing = False
        self.include_visuals = True
        self.pending_poll = False
        self.pending_commands = []
        self.process.readyReadStandardOutput.connect(self.read)
        self.process.readyReadStandardError.connect(self.read_error)
        self.process.errorOccurred.connect(
            lambda error: self.failed.emit(self.process.errorString()) if not self.closing else None
        )
        self.process.finished.connect(self.finished)
        self.timer = QTimer(self)
        self.timer.setInterval(33)
        self.timer.timeout.connect(self.poll)
        self.process.started.connect(self.started)
        if WINDOWS:
            from pathlib import Path

            binary = Path(binary).with_suffix(".exe")
            environment = QProcessEnvironment.systemEnvironment()
            environment.insert("VICIOUS_SID_LANGUAGE", LANGUAGE)
            self.process.setProcessEnvironment(environment)
        self.process.start(str(binary), list(arguments))

    def started(self):
        for command in self.pending_commands:
            self.process.write(command)
        self.pending_commands.clear()
        self.timer.start()

    def send(self, op, **values):
        command = (
            json.dumps(dict(op=op, **values), ensure_ascii=False, allow_nan=False, default=dict)
            + "\n"
        ).encode()
        if self.process.state() == QProcess.ProcessState.Running:
            self.process.write(command)
        elif self.process.state() == QProcess.ProcessState.Starting:
            self.pending_commands.append(command)

    def poll(self):
        if not self.pending_poll:
            self.pending_poll = True
            self.send("snapshot", visuals=self.include_visuals)

    def read(self):
        self.buffer.extend(bytes(self.process.readAllStandardOutput()))
        while b"\n" in self.buffer:
            line, _, self.buffer = self.buffer.partition(b"\n")
            try:
                message = json.loads(line, parse_constant=invalid_constant)
                if not isinstance(message, dict):
                    raise ValueError("Engine-Ereignis ist kein Objekt.")
            except (ValueError, UnicodeError):
                self.pending_poll = False
                self.failed.emit(tr("Die Audio-Engine hat eine ungültige Antwort geliefert."))
                continue
            event = message.get("event")
            if event == "state":
                self.pending_poll = False
                self.state = merge_snapshot(self.state, message)
                self.stateChanged.emit(self.state)
            elif event == "library":
                self.libraryChanged.emit(message)
            elif event == "ready":
                self.ready.emit(message)
            elif event == "error":
                self.pending_poll = False
                self.failed.emit(message.get("message", tr("Unbekannter Fehler")))

    def read_error(self):
        self.stderr.extend(bytes(self.process.readAllStandardError()))
        self.stderr = self.stderr[-8192:]

    def finished(self, code, status):
        self.timer.stop()
        if not self.closing:
            self.state = merge_snapshot(self.state, {"state": "Stopped"})
            self.stateChanged.emit(self.state)
            detail = self.stderr.decode(errors="replace").strip()
            message = tr("Die Audio-Engine wurde beendet ({code}).", code=code)
            self.failed.emit(f"{message} {detail}" if detail else message)

    def close(self):
        self.closing = True
        self.timer.stop()
        self.send("quit")
        self.process.closeWriteChannel()
        if not self.process.waitForFinished(5000):
            self.process.terminate()
            if not self.process.waitForFinished(1000):
                self.process.kill()
                self.process.waitForFinished(1000)
