#!/usr/bin/env python3
"""Echter Qt-/Engine-Lauf auf einem isolierten X11-Display, mit eigenen Daten."""

import argparse
import json
from pathlib import Path
import tempfile
import time
from PySide6.QtCore import Qt
from PySide6.QtGui import QFontInfo
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication
from vicious_sid.bridge import Engine
from vicious_sid.window import PlayerWindow
from vicious_sid.dialogs import (
    SettingsDialog,
    PlaybackDialog,
    MixDialog,
    ExportDialog,
    CollectionDialog,
)
from fixtures import write_sid

parser = argparse.ArgumentParser()
parser.add_argument("app")
parser.add_argument("evidence")
args = parser.parse_args()
base = Path(args.app).resolve()
evidence = Path(args.evidence).resolve()
evidence.mkdir(parents=True, exist_ok=True)
app = QApplication([])
app.setStyle("Fusion")
failures = []


def wait(condition, label, seconds=12):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        app.processEvents()
        QTest.qWait(20)
        if condition():
            return
    raise AssertionError(label)


with tempfile.TemporaryDirectory(prefix="vicious-gui-smoke-") as directory:
    temporary = Path(directory)
    root = temporary / "music"
    root.mkdir()
    sid = write_sid(root / "Composer" / "Reference.sid")
    multi = write_sid(root / "Other" / "Multi.sid", 3, "Three SID Reference")
    engine = Engine(
        base / "bin/vicious-sid-desktop-engine",
        ["--support-dir", str(temporary / "support"), "--root", str(root)],
    )
    window = PlayerWindow(engine, base / "resources", (base / "VERSION").read_text().strip())
    window.resize(1200, 700)
    window.show()
    engine.failed.connect(failures.append)
    try:
        wait(
            lambda: window.sidebar.total == 2 and window.state.get("state") == "Playing",
            "Bibliothek und Autoplay",
        )
        wait(lambda: window.state.get("elapsed", 0) > 0.5, "Wiedergabefortschritt")
        window.send("pause")
        wait(lambda: window.state.get("state") == "Paused", "Pause")
        # Den tatsächlich gewählten Schnitt abfragen, nicht nur den Wunsch aus dem Stylesheet.
        assert app.property("viciousFontsLoaded")
        assert window.sidebar.search.fontInfo().family() == "Geist"
        for widget in (
            window.transport.elapsed,
            window.analysis.scope.filter,
            window.mini_player.time,
        ):
            widget.ensurePolished()
            assert widget.fontInfo().family() == "Geist Mono" and widget.fontInfo().fixedPitch()
        trace = QFontInfo(window.analysis.scope.trace_font)
        assert trace.family() == "Geist Mono" and trace.pixelSize() == 11
        position = window.state["elapsed"]
        QTest.qWait(300)
        app.processEvents()
        assert abs(window.state["elapsed"] - position) < 0.08
        assert window.state["chips"][0]["voices"][0]["hertz"] > 0
        snapshot = window.state
        try:
            snapshot["export"]["progress"] = {"fraction": 1}
        except TypeError:
            pass
        else:
            raise AssertionError("Qt-Empfänger konnte den Engine-Snapshot ändern.")
        window.send("endTime", value="3600")
        wait(lambda: window.transport.duration.text() == "1:00:00", "Stundenformat aus der Engine")
        assert snapshot["durationText"] != "1:00:00"
        window.send("endTime", value="")
        wait(
            lambda: window.state.get("durationSource") != "personal",
            "Persönliche Länge zurücksetzen",
        )
        window.grab().save(str(evidence / "linux-light.png"))
        window.centralWidget().grab().save(str(evidence / "linux-light-content.png"))

        def geometry():
            from PySide6.QtWidgets import QWidget

            result = dict(
                sidebar=window.sidebar.width(),
                mainMinimum=window.splitter.widget(1).minimumSizeHint().width(),
            )
            for name in ["toolbar", "scrubber", "loopbar"]:
                widget = window.findChild(QWidget, name)
                point = widget.mapTo(window.centralWidget(), widget.rect().topLeft())
                result[name] = [point.x(), point.y(), widget.width(), widget.height()]
            result["scopeY"] = window.analysis.scope.mapTo(
                window.centralWidget(), window.analysis.scope.rect().topLeft()
            ).y()
            return result

        layout_evidence = {"normal": geometry()}

        window.toggle_theme()
        QTest.qWait(100)
        window.grab().save(str(evidence / "linux-dark.png"))
        window.toggle_theme()
        window.transport.volume.setValue(35)
        wait(lambda: window.state.get("volume") == 0.35, "Lautstärkeregler")
        window.transport.model_box.setCurrentIndex(2)
        wait(lambda: window.state.get("model") == 8580, "SID-Modellregler")
        window.transport.clock_box.setCurrentIndex(2)
        wait(
            lambda: window.state.get("clock") == "ntsc" and not window.state.get("seeking"),
            "Taktregler",
        )
        window.transport.model_box.setCurrentIndex(0)
        window.transport.clock_box.setCurrentIndex(0)
        window.transport.volume.setValue(100)
        wait(
            lambda: (
                window.state.get("clock") == "auto"
                and window.state.get("volume") == 1
                and not window.state.get("seeking")
            ),
            "Klangvorgaben zurücksetzen",
        )
        window.send("stop")
        wait(lambda: window.state.get("state") == "Stopped", "Stopp")
        window.send("seek", seconds=2)
        wait(lambda: abs(window.state.get("elapsed", 0) - 2) < 0.05, "Seek bei Stopp")
        QTest.mouseClick(window.transport.transport_buttons["play"], Qt.MouseButton.LeftButton)
        wait(
            lambda: window.state.get("state") == "Playing" and window.state.get("elapsed", 0) > 2.2,
            "Play übernimmt gepufferten Seek",
        )
        QTest.mouseClick(window.transport.transport_buttons["play"], Qt.MouseButton.LeftButton)
        wait(lambda: window.state.get("state") == "Paused", "Play/Pause-Knopf")
        window.subtune(1)
        wait(lambda: window.state.get("subtune") == 1, "Subtune-Wechsel")
        window.send("favorite", id="Composer/Reference.sid")
        wait(lambda: any(row.get("favorite") for row in window.sidebar.rows), "Favorit")
        window.sidebar.search.setText("chips:3")
        wait(
            lambda: len(window.sidebar.rows) == 1 and window.sidebar.rows[0]["name"] == "Multi",
            "Core-Metadatensuche",
        )
        index = window.sidebar.track_model.index(0)
        QTest.mouseClick(
            window.sidebar.track_view.viewport(),
            Qt.MouseButton.LeftButton,
            pos=window.sidebar.track_view.visualRect(index).center(),
        )
        wait(lambda: len(window.state.get("chips", [])) == 3, "Titelliste wählt 3SID")
        window.sidebar.search.clear()
        wait(lambda: len(window.sidebar.rows) == 2, "Suche löschen")
        window.send("mute", channel=3)
        wait(lambda: window.state["mixMuted"][3], "Stimme 4 stumm")
        window.send("solo", channel=7)
        wait(lambda: 7 in window.state["solos"], "3SID-Solo")
        for mode, name in [(1, "piano"), (2, "registers"), (0, "multi")]:
            window.analysis.mode.setCurrentIndex(mode)
            QTest.qWait(80)
            window.grab().save(str(evidence / f"linux-{name}.png"))
        window.send("createList", name="Reference list")
        wait(
            lambda: len(window.state.get("listening", {}).get("lists", [])) > 0,
            "Hörliste sichern",
        )
        window.sidebar.change_page(1)
        window.sidebar.tabs.select(1)
        QTest.mouseClick(window.sidebar.list_play, Qt.MouseButton.LeftButton)
        wait(
            lambda: (
                (window.state.get("listening", {}).get("queue") or {}).get("kind") == "savedList"
            ),
            "Hörliste per Knopf starten",
        )
        window.send("queueSelection")
        wait(
            lambda: (
                (window.state.get("listening", {}).get("queue") or {}).get("kind") == "selection"
            ),
            "Auswahl als Hörfolge",
        )
        window.send("bookmark", name="Reference bookmark")
        wait(
            lambda: len(window.state.get("history", {}).get("bookmarks", [])) == 1,
            "Lesezeichen",
        )
        window.send("note", text="Reference note")
        wait(lambda: len(window.state.get("history", {}).get("notes", [])) == 1, "Notiz")
        for page, name in [(1, "lists"), (2, "queue"), (3, "history")]:
            window.sidebar.change_page(page)
            window.sidebar.tabs.select(page)
            QTest.qWait(80)
            window.grab().save(str(evidence / f"linux-{name}.png"))
        window.sidebar.change_page(0)
        window.sidebar.tabs.select(0)
        for cls, name in [
            (SettingsDialog, "settings"),
            (PlaybackDialog, "playback"),
            (MixDialog, "mix"),
            (ExportDialog, "export"),
            (CollectionDialog, "collection"),
        ]:
            dialog = cls(window)
            window.dialogs.append(dialog)
            dialog.show()
            QTest.qWait(180)
            app.processEvents()
            if cls is ExportDialog:
                window.show_export()
                assert [d for d in window.dialogs if isinstance(d, ExportDialog)] == [dialog]
                wait(lambda: dialog.items.isEnabled() and dialog.items.count(), "Exportvorschau")
                export = window.state["export"]
                common = set.intersection(*(set(item["activeChips"]) for item in export["items"]))
                for chip in range(3):
                    assert dialog.mix.model().item(2 + chip * 3).isEnabled() == (chip in common)
                if dialog.format.count() > 1:
                    dialog.format.setCurrentIndex(1)
                    assert not dialog.items.isEnabled()
                    wait(lambda: dialog.items.isEnabled(), "Bestätigung des Exportformats")
                    assert dialog.format.currentData() == window.state["export"]["format"]
            dialog.grab().save(str(evidence / f"linux-{name}.png"))
            dialog.close()
        window.toggle_mini()
        QTest.qWait(80)
        assert window.width() <= 600 and window.height() < 120
        window.grab().save(str(evidence / "linux-mini.png"))
        window.toggle_mini()
        window.resize(800, 560)
        QTest.qWait(80)
        window.grab().save(str(evidence / "linux-narrow.png"))
        layout_evidence["narrow"] = geometry()
        (evidence / "layout.json").write_text(json.dumps(layout_evidence, indent=2))
        window.send("pause")
        wait(lambda: window.state.get("state") == "Paused", "Abschlusspause")
        result = dict(
            result="passed",
            checks=[
                "Autoplay",
                "Pause erhält Position",
                "Schreibgeschützter Snapshot mit Stundenformat aus Swift",
                "Seek bei Stopp",
                "Play/Pause per Klick",
                "Lautstärke-, Modell- und Taktregler",
                "Subtune",
                "Favorit",
                "Metadatensuche",
                "3SID",
                "Mute/Solo",
                "Hörliste",
                "Hörfolge",
                "Lesezeichen",
                "Notiz",
                "Mini-Player",
            ],
            errors=failures,
        )
        assert not failures, failures
        (evidence / "result.json").write_text(json.dumps(result, indent=2, ensure_ascii=False))
        print(json.dumps(result, ensure_ascii=False))
    except Exception:
        print(
            json.dumps(
                dict(
                    rows=window.sidebar.rows,
                    state=window.state,
                    errors=failures,
                    stderr=engine.stderr.decode(errors="replace"),
                ),
                ensure_ascii=False,
                default=dict,
            ),
            flush=True,
        )
        raise
    finally:
        window.close()
        engine.close()
