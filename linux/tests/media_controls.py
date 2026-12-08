#!/usr/bin/env python3
"""Medienbefehle über echten Sitzungs-D-Bus, Qt-Fenster und Audio-Engine."""

import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import time
from PySide6.QtCore import QObject, SLOT, Slot
from PySide6.QtDBus import QDBusConnection
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication
from vicious_sid.bridge import Engine
from vicious_sid.window import PlayerWindow
from vicious_sid.mpris import MPRIS, PATH, PLAYER, SERVICE
from fixtures import write_sid

parser = argparse.ArgumentParser()
parser.add_argument("app", type=Path)
args = parser.parse_args()
base = args.app.resolve()
app = QApplication([])
app.setQuitOnLastWindowClosed(False)
app.setStyle("Fusion")


def wait(condition, label, seconds=10):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        app.processEvents()
        QTest.qWait(20)
        if condition():
            return
    raise AssertionError(label)


def call(method, *arguments):
    process = subprocess.Popen(
        [
            "gdbus",
            "call",
            "--session",
            "--dest",
            mpris.service,
            "--object-path",
            PATH,
            "--method",
            method,
            *arguments,
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    try:
        wait(lambda: process.poll() is not None, method, 5)
        output, error = process.communicate(timeout=1)
        assert process.returncode == 0, error.decode()
        return output.decode()
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()


def transport(method, state):
    call(PLAYER + "." + method)
    # Verdeckte Fenster fragen absichtlich nur selten ab; hier den Befehl direkt abnehmen.
    window.send("snapshot", visuals=False)
    wait(lambda: window.state.get("state") == state, method + " → " + state)


def property_value(name):
    return call("org.freedesktop.DBus.Properties.Get", PLAYER, name)


class Observer(QObject):
    def __init__(self):
        super().__init__()
        self.changes = []

    @Slot(str, "QVariantMap", "QStringList")
    def changed(self, interface, values, invalidated):
        if interface == PLAYER:
            self.changes.append(values)


with tempfile.TemporaryDirectory(prefix="vicious-media-controls-") as directory:
    temporary = Path(directory)
    root = temporary / "Music"
    root.mkdir()
    engine = Engine(
        base / "bin/vicious-sid-desktop-engine",
        ["--support-dir", str(temporary / "Support"), "--root", str(root)],
    )
    window = PlayerWindow(engine, base / "resources", "media-controls-test")
    errors = []
    snapshots = []
    engine.failed.connect(errors.append)
    engine.stateChanged.connect(snapshots.append)
    window.show()
    mpris = MPRIS(window)
    observer = Observer()
    try:
        assert mpris.active, "MPRIS-Registrierung"
        assert mpris.bus.connect(
            mpris.service,
            PATH,
            "org.freedesktop.DBus.Properties",
            "PropertiesChanged",
            observer,
            SLOT("changed(QString,QVariantMap,QStringList)"),
        )
        wait(lambda: bool(window.state) and not window.state.get("scanning"), "Leere Bibliothek")
        properties = call("org.freedesktop.DBus.Properties.GetAll", PLAYER)
        for name in ("CanPlay", "CanPause", "CanSeek", "CanGoNext", "CanGoPrevious"):
            assert f"'{name}': <false>" in properties, properties
        assert "{}" in property_value("Metadata")
        transport("PlayPause", "Stopped")
        transport("Play", "Stopped")
        transport("Pause", "Stopped")

        # Ein späterer Scan füllt die Bibliothek, ohne einen Titel auszuwählen.
        write_sid(root / "First.sid", title="Media first")
        window.send("rescan")
        wait(lambda: window.sidebar.total == 1, "Ein Titel ohne Auswahl")
        assert not window.state.get("trackID"), window.state
        assert "true" in property_value("CanPlay")
        wait(
            lambda: any(
                p.get("CanPlay") is True and p.get("CanPause") is False for p in observer.changes
            ),
            "Bibliothek meldet CanPlay",
        )
        engine.timer.stop()
        before = len(snapshots)
        call(PLAYER + ".Play")
        call(PLAYER + ".Pause")
        window.send("snapshot", visuals=False)
        wait(lambda: len(snapshots) > before, "Erste Auswahl mit schnellem Play/Pause")
        assert window.state["state"] == "Paused", (
            "Pause vor dem ersten Titel-Snapshot ging verloren"
        )
        engine.timer.start()
        transport("PlayPause", "Playing")
        wait(lambda: window.state.get("title") == "Media first", "Ersten Titel starten")
        wait(
            lambda: any(
                p.get("CanPause") is True and p.get("CanSeek") is True for p in observer.changes
            ),
            "Titelauswahl meldet Fähigkeiten",
        )
        wait(lambda: window.state.get("elapsed", 0) > 0.7, "Fortschreitende Wiedergabe")
        position = window.state["elapsed"]
        transport("Play", "Playing")
        transport("Play", "Playing")
        assert window.state["elapsed"] >= position, "Play hat neu gestartet"
        transport("Pause", "Paused")
        position = window.state["elapsed"]
        transport("Pause", "Paused")
        announcements = len(observer.changes)
        QTest.qWait(250)
        assert abs(window.state["elapsed"] - position) < 0.1, "Pause läuft weiter"
        assert len(observer.changes) == announcements, "Unveränderter Zustand wird neu gemeldet"
        transport("Play", "Playing")
        assert window.state["elapsed"] >= position - 0.1, "Pause verlor die Position"

        window.showMinimized()
        wait(window.isMinimized, "Minimiertes Fenster")
        transport("PlayPause", "Paused")
        transport("PlayPause", "Playing")
        window.hide()
        transport("Stop", "Stopped")
        assert window.state["elapsed"] < 0.1
        transport("Stop", "Stopped")
        transport("PlayPause", "Playing")
        assert window.state["elapsed"] < 0.5, "Stop verlor den Neustart am Anfang"

        # Veraltete UI-Abfragen dürfen schnelle Befehle nicht verschlucken oder umdeuten.
        engine.timer.stop()
        before = len(snapshots)
        call(PLAYER + ".PlayPause")
        call(PLAYER + ".PlayPause")
        window.send("snapshot", visuals=False)
        wait(lambda: len(snapshots) > before, "Antwort nach schnellem PlayPause")
        assert window.state["state"] == "Playing", "Zweites PlayPause ging verloren"
        before = len(snapshots)
        call(PLAYER + ".Pause")
        call(PLAYER + ".Play")
        window.send("snapshot", visuals=False)
        wait(lambda: len(snapshots) > before, "Antwort nach schnellem Pause/Play")
        assert window.state["state"] == "Playing", "Play nach Pause ging verloren"
        engine.timer.start()

        # Eine Datei kann mehrere explizite Subtunes in einer Hörliste enthalten.
        window.send("createList", name="Subtunes", trackID=window.state["trackID"])
        wait(lambda: bool(window.state.get("listening", {}).get("lists")), "Hörliste")
        listing = window.state["listening"]["lists"][0]
        window.send("listSubtune", listID=listing["id"], id=listing["entries"][0]["id"], value=0)
        window.send("appendCurrent", id=listing["id"])
        wait(
            lambda: len(window.state["listening"]["lists"][0]["entries"]) == 2,
            "Zweiter Hörlisteneintrag",
        )
        listing = window.state["listening"]["lists"][0]
        window.send("listSubtune", listID=listing["id"], id=listing["entries"][1]["id"], value=1)
        window.send("playList", id=listing["id"])
        wait(
            lambda: (
                len((window.state.get("listening", {}).get("queue") or {}).get("items", [])) == 2
            ),
            "Hörfolge mit zwei Einträgen derselben Datei",
        )
        assert window.sidebar.total == 1
        assert "true" in property_value("CanGoNext")
        assert "true" in property_value("CanGoPrevious")
        call(PLAYER + ".Next")
        wait(lambda: window.state.get("subtune") == 1, "Nächster Subtune der Hörfolge")
        call(PLAYER + ".Previous")
        wait(lambda: window.state.get("subtune") == 0, "Vorheriger Subtune der Hörfolge")
        window.send("queueEnd")
        wait(lambda: not window.state["listening"].get("queue"), "Hörfolge beenden")

        write_sid(root / "Second.sid", title="Media second")
        window.send("rescan")
        wait(lambda: window.sidebar.total == 2, "Zweiter Titel")
        wait(
            lambda: any(
                p.get("CanGoNext") is True and p.get("CanGoPrevious") is True
                for p in observer.changes
            ),
            "Bibliothek meldet Titelwechsel",
        )
        call(PLAYER + ".Next")
        wait(lambda: window.state.get("title") == "Media second", "Nächster Titel")
        call(PLAYER + ".Previous")
        wait(lambda: window.state.get("title") == "Media first", "Vorheriger Titel")
        window.send("clear")
        wait(lambda: window.sidebar.total == 0 and not window.state.get("trackID"), "Liste leeren")
        wait(
            lambda: any(
                p.get("CanPlay") is False
                and p.get("CanPause") is False
                and p.get("CanGoNext") is False
                for p in observer.changes[1:]
            ),
            "Leere Liste meldet Fähigkeiten",
        )
        assert not errors, errors
        assert observer.changes, "Keine typisierten PropertiesChanged-Signale"
        mpris.close()
        mpris.close()
        assert not mpris.bus.interface().isServiceRegistered(SERVICE).value()

        # Mehrere Datenverzeichnisse dürfen den stabilen Busnamen nicht gegenseitig stehlen.
        blocker = QDBusConnection.connectToBus(
            QDBusConnection.BusType.SessionBus, "media-controls-blocker"
        )
        try:
            assert blocker.registerService(SERVICE)
            holder = QObject()
            holder.engine, holder.state, holder.settings, holder.total = engine, {}, {}, 0
            mpris = MPRIS(holder)
            assert mpris.active and mpris.service.startswith(SERVICE + ".instance")
            assert "CanPlay" in call("org.freedesktop.DBus.Properties.GetAll", PLAYER)
            mpris.close()
            assert blocker.interface().isServiceRegistered(SERVICE).value()
        finally:
            mpris.close()
            blocker.unregisterService(SERVICE)
            QDBusConnection.disconnectFromBus("media-controls-blocker")

        # Ein belegter Objektpfad darf keine scheinbar erfolgreiche Registrierung hinterlassen.
        bus = QDBusConnection.sessionBus()
        occupied = QObject()
        assert bus.registerObject(PATH, occupied)
        try:
            holder = QObject()
            holder.engine, holder.state, holder.settings, holder.total = engine, {}, {}, 0
            mpris = MPRIS(holder)
            assert not mpris.active
            assert not bus.interface().isServiceRegistered(SERVICE).value()
            mpris.close()
            assert bus.objectRegisteredAt(PATH) == occupied
        finally:
            bus.unregisterObject(PATH)
        print(
            json.dumps(
                dict(
                    result="passed",
                    checks=[
                        "GetAll und PropertiesChanged mit Desktop-Fähigkeiten",
                        "Leere Bibliothek und erster Titel ohne Auswahl",
                        "Play/Pause idempotent und Position erhalten",
                        "PlayPause minimiert und ausgeblendet",
                        "Schnelle Befehle zwischen UI-Abfragen",
                        "Play/Pause vor dem ersten Titel-Snapshot",
                        "Subtune-Hörfolge mit nur einer SID-Datei",
                        "Stop und Neustart am Titelanfang",
                        "Next/Previous und Bibliotheksänderungen",
                        "Registrierung beim Beenden freigegeben",
                        "Belegter Busname und fehlgeschlagene Objektregistrierung",
                    ],
                ),
                ensure_ascii=False,
            )
        )
    finally:
        mpris.close()
        window.close()
        engine.close()
