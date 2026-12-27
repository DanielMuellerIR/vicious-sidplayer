"""Integration des Qt-Fensters mit dem nativen Windows-Host."""

import ctypes
from ctypes import wintypes
import os

from PySide6.QtCore import QTimer


class WindowsIntegration:
    COMMANDS = ("", "play", "pause", "stop", "mediaNext", "mediaPrevious", "seek")

    def __init__(self, window):
        self.window = window
        self.ready_handle = os.environ.pop("VICIOUS_WINDOWS_STARTUP_EVENT", None)
        window.engine.ready.connect(self.engine_ready)
        self.session = None
        self.last = None
        kernel = ctypes.windll.kernel32
        kernel.GetModuleHandleW.restype = wintypes.HMODULE
        self.host = ctypes.WinDLL(None, handle=kernel.GetModuleHandleW(None))
        # Beim direkten Test über python.exe fehlt der native SMTC-Adapter.
        if not hasattr(self.host, "media_open"):
            return
        handle, number, text = wintypes.HANDLE, ctypes.c_double, ctypes.c_wchar_p
        self.host.media_open.argtypes = [wintypes.HWND]
        self.host.media_open.restype = handle
        self.host.media_close.argtypes = [handle]
        self.host.media_close.restype = None
        self.host.media_next.argtypes = [handle, ctypes.POINTER(number)]
        self.host.media_next.restype = ctypes.c_int
        self.host.media_update.argtypes = [handle, ctypes.c_int, text, text, number, number]
        self.host.media_update.restype = None
        self.session = self.host.media_open(int(window.winId()))
        if self.session:
            self.timer = QTimer(window)
            self.timer.timeout.connect(self.poll)
            self.timer.start(80)

    def poll(self):
        state = self.window.state
        position = ctypes.c_double()
        while command := self.host.media_next(self.session, ctypes.byref(position)):
            if command == 6:
                if 0 <= position.value <= state.get("duration", 0):
                    self.window.send("seek", seconds=position.value)
            else:
                self.window.send(self.COMMANDS[command])
        status = {"Playing": 2, "Paused": 1}.get(state.get("state"), 0)
        values = (
            status,
            state.get("title", ""),
            state.get("composer", ""),
            round(state.get("elapsed", 0), 0),
            state.get("duration", 0),
        )
        if values != self.last:
            self.host.media_update(self.session, *values)
            self.last = values

    def engine_ready(self, message):
        if message.get("profileReadable") is True:
            QTimer.singleShot(0, self.confirm)

    def confirm(self):
        if not self.ready_handle or not self.window.isVisible():
            return
        handle = wintypes.HANDLE(int(self.ready_handle))
        self.ready_handle = None
        ctypes.windll.kernel32.SetEvent(handle)
        ctypes.windll.kernel32.CloseHandle(handle)

    def close(self):
        if self.session:
            self.timer.stop()
            self.host.media_close(self.session)
            self.session = None
