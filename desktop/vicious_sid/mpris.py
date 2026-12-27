"""MPRIS über typisierte Qt-Adaptoren, ohne zusätzlichen Netzwerkdienst."""

import hashlib
import os
from PySide6.QtCore import ClassInfo, Property, QMetaType, QUrl, Slot, qWarning
from PySide6.QtDBus import (
    QDBusAbstractAdaptor,
    QDBusArgument,
    QDBusConnection,
    QDBusMessage,
    QDBusObjectPath,
)

from .localization import tr

ROOT = "org.mpris.MediaPlayer2"
PLAYER = ROOT + ".Player"
PATH = "/org/mpris/MediaPlayer2"
SERVICE = ROOT + ".vicioussid"


@ClassInfo(**{"D-Bus Interface": ROOT})
class RootAdaptor(QDBusAbstractAdaptor):
    def __init__(self, window):
        super().__init__(window)
        self.window = window

    @Slot()
    def Raise(self):
        self.window.showNormal()
        self.window.raise_()
        self.window.activateWindow()

    @Slot()
    def Quit(self):
        self.window.close()

    CanQuit = Property(bool, lambda self: True, constant=True)
    CanRaise = Property(bool, lambda self: True, constant=True)
    HasTrackList = Property(bool, lambda self: False, constant=True)
    Identity = Property(str, lambda self: "Vicious SID Player", constant=True)
    DesktopEntry = Property(str, lambda self: "vicious-sid-player", constant=True)
    SupportedUriSchemes = Property("QStringList", lambda self: ["file"], constant=True)
    SupportedMimeTypes = Property("QStringList", lambda self: ["audio/prs.sid"], constant=True)


@ClassInfo(**{"D-Bus Interface": PLAYER})
class PlayerAdaptor(QDBusAbstractAdaptor):
    def __init__(self, window):
        super().__init__(window)
        self.window = window

    def track_id(self):
        key = self.window.state.get("trackID", "") + ":" + str(self.window.state.get("subtune", 0))
        return PATH + "/track/" + hashlib.sha256(key.encode()).hexdigest()

    @Slot()
    def Play(self):
        if self.CanPlay:
            self.window.send("play")

    @Slot()
    def Pause(self):
        # Zwischen zwei Snapshots kann Play bereits einen Titel ausgewählt haben.
        self.window.send("pause")

    @Slot()
    def PlayPause(self):
        # Der Core entscheidet anhand des aktuellen Audiozustands, auch zwischen UI-Abfragen.
        if self.CanPlay:
            self.window.send("toggle")

    @Slot()
    def Stop(self):
        self.window.send("stop")

    @Slot()
    def Next(self):
        self.window.send("mediaNext")

    @Slot()
    def Previous(self):
        self.window.send("mediaPrevious")

    def can_navigate(self):
        queue = self.window.state.get("listening", {}).get("queue")
        if queue is not None:
            return len(queue.get("items", [])) > 1
        return self.window.total > 1

    @Slot("qlonglong")
    def Seek(self, offset):
        if self.CanSeek:
            self.window.skip(offset / 1000000)

    @Slot(QDBusObjectPath, "qlonglong")
    def SetPosition(self, track, position):
        if (
            self.CanSeek
            and track.path() == self.track_id()
            and 0 <= position / 1000000 <= self.window.state.get("duration", 0)
        ):
            self.window.send("seek", seconds=position / 1000000)

    @Slot(str)
    def OpenUri(self, uri):
        url = QUrl(uri)
        if url.isLocalFile() and url.toLocalFile().lower().endswith(".sid"):
            self.window.send("open", paths=[url.toLocalFile()])

    def metadata(self):
        state = self.window.state
        if not state.get("trackID"):
            return {}
        return {
            "mpris:trackid": QDBusObjectPath(self.track_id()),
            "xesam:title": state.get("title", ""),
            "xesam:artist": [state.get("composer", "")],
            "xesam:url": QUrl.fromLocalFile(state.get("path", "")).toString(),
        }

    def set_volume(self, value):
        self.window.send("volume", value=max(0, min(1, value)))

    def set_shuffle(self, value):
        self.window.change_setting("shuffle", value)

    PlaybackStatus = Property(str, lambda self: self.window.state.get("state", "Stopped"))
    Metadata = Property("QVariantMap", metadata)
    Position = Property(
        "qlonglong", lambda self: round(self.window.state.get("elapsed", 0) * 1000000)
    )
    Volume = Property(float, lambda self: float(self.window.state.get("volume", 1)), set_volume)
    Shuffle = Property(bool, lambda self: self.window.settings.get("shuffle", False), set_shuffle)
    Rate = Property(float, lambda self: 1.0, lambda self, value: None)
    MinimumRate = Property(float, lambda self: 1.0, constant=True)
    MaximumRate = Property(float, lambda self: 1.0, constant=True)
    CanPlay = Property(
        bool, lambda self: bool(self.window.state.get("trackID")) or self.window.total > 0
    )
    CanPause = Property(bool, lambda self: bool(self.window.state.get("trackID")))
    CanSeek = Property(bool, lambda self: bool(self.window.state.get("trackID")))
    CanControl = Property(bool, lambda self: True, constant=True)
    CanGoNext = Property(bool, can_navigate)
    CanGoPrevious = Property(bool, can_navigate)


class MPRIS:
    def __init__(self, window):
        self.window = window
        self.bus = QDBusConnection.sessionBus()
        self.root = RootAdaptor(window)
        self.player = PlayerAdaptor(window)
        self.previous = None
        self.service = SERVICE
        self.active = False
        if self.bus.isConnected():
            registered = self.bus.registerService(self.service)
            if not registered:
                self.service = f"{SERVICE}.instance{os.getpid()}"
                registered = self.bus.registerService(self.service)
            if registered:
                self.active = self.bus.registerObject(
                    PATH, window, QDBusConnection.RegisterOption.ExportAdaptors
                )
                if not self.active:
                    self.bus.unregisterService(self.service)
        if not self.active:
            qWarning(
                tr(
                    "MPRIS-Registrierung fehlgeschlagen. Die Mediensteuerung des Desktops ist nicht verfügbar."
                )
            )
            return
        window.engine.stateChanged.connect(self.changed)
        window.engine.libraryChanged.connect(self.changed)
        self.changed()

    def close(self):
        if self.active:
            self.window.engine.stateChanged.disconnect(self.changed)
            self.window.engine.libraryChanged.disconnect(self.changed)
            self.bus.unregisterObject(PATH)
            self.bus.unregisterService(self.service)
            self.active = False

    def changed(self, _snapshot=None):
        if not self.active:
            return
        values = dict(
            PlaybackStatus=self.player.PlaybackStatus,
            Metadata=self.player.metadata(),
            Volume=self.player.Volume,
            Shuffle=self.player.Shuffle,
            CanPlay=self.player.CanPlay,
            CanPause=self.player.CanPause,
            CanSeek=self.player.CanSeek,
            CanGoNext=self.player.CanGoNext,
            CanGoPrevious=self.player.CanGoPrevious,
        )
        if values == self.previous:
            return
        self.previous = values
        signal = QDBusMessage.createSignal(
            PATH, "org.freedesktop.DBus.Properties", "PropertiesChanged"
        )
        # Eine leere Python-Liste wird als av statt des vorgeschriebenen as gesendet.
        invalidated = QDBusArgument()
        invalidated.beginArray(QMetaType.Type.QString)
        invalidated.endArray()
        signal.setArguments([PLAYER, values, invalidated])
        self.bus.send(signal)
