"""Echte Qt-Fenster bei variabler Skalierung, inklusive Tastatur und Accessibility."""

import argparse
from pathlib import Path
import sys
import tempfile
import time

from PySide6.QtCore import Qt
from PySide6.QtGui import QAccessible, QFontMetrics
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication, QWidget

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "linux" / "tests"))
from fixtures import write_sid  # noqa: E402


def wait(condition, label):
    end = time.monotonic() + 10
    while not condition():
        if time.monotonic() > end:
            raise AssertionError(label)
        QTest.qWait(20)


def check(bundle, output, language, work):
    # Direkt aus dem gebauten Paket laden, damit fehlende Schriften auffallen.
    sys.path.insert(0, str(bundle / "app"))
    from vicious_sid import localization

    localization.LANGUAGE = language
    from vicious_sid.bridge import Engine
    from vicious_sid.window import PlayerWindow

    app = QApplication([])
    app.setStyle("Fusion")
    output.mkdir(exist_ok=True, parents=True)
    music = work / "Übung"
    write_sid(music / "Wave.sid", 3, "Synthetic Reference 0123456789")
    engine = Engine(
        bundle / "bin/vicious-sid-desktop-engine",
        ["--support-dir", str(work / "profile"), "--root", str(music)],
    )
    window = PlayerWindow(engine, bundle / "resources", (bundle / "VERSION").read_text().strip())
    errors = []
    engine.failed.connect(errors.append)
    window.show()
    try:
        wait(lambda: window.state.get("state") == "Playing", "Kein Start")
        window.send("pause")
        wait(lambda: window.state["state"] == "Paused", "Keine Pause")
        scale = round(window.devicePixelRatioF() * 100)
        print(language, scale, flush=True)
        # Beim echten Windows-Desktop begrenzt die verfügbare Fläche das Fenster.
        # Die komplette Matrix läuft auf dem konfigurierten Offscreen-Bildschirm.
        available = window.screen().availableGeometry().width()
        widths = (800, 1200, 1600)
        if app.platformName() == "windows":
            widths = [width for width in widths if width <= available]
            assert widths, "Bildschirm zu schmal für das Hauptfenster"
        for width in widths:
            window.resize(width, 700)
            window.splitter.setSizes([240, width - 241])
            QTest.qWait(100)
            toolbar = window.findChild(QWidget, "toolbar")
            print(
                width,
                window.width(),
                window.sidebar.width(),
                window.transport.width(),
                toolbar.height(),
                flush=True,
            )
            assert window.width() == width
            assert 180 <= window.sidebar.width() <= 600 and window.transport.width() >= 560
            for i in range(toolbar.layout().count()):
                rect = toolbar.layout().itemAt(i).geometry()
                assert toolbar.rect().contains(rect), (toolbar.rect(), rect)
            for theme in ("light", "dark"):
                window.change_setting("theme", theme)
                window.apply_appearance()
                QTest.qWait(80)
                assert window.sidebar.search.fontInfo().family() == "Geist"
                assert window.transport.duration.fontInfo().family() == "Geist Mono"
                scope = window.analysis.scope
                caption = "SID 3 V3 | SAW | [GATE:AUS] | Freq.: 9999 Hz | Hüllk.: 100% | STUMM"
                assert (
                    QFontMetrics(scope.trace_font).horizontalAdvance(caption) + 10
                    <= scope.mutes[0].x()
                )
                if width == 1200 or scale == 100:
                    assert window.grab().save(
                        str(output / f"{language}-{scale}-{width}-{theme}.png")
                    )
        for index in range(4):
            tab = window.sidebar.tabs.group.button(index)
            interface = QAccessible.queryAccessibleInterface(tab)
            assert interface.text(QAccessible.Text.Name) and interface.state().checkable
            QTest.keyClick(window, Qt.Key.Key_1 + index, Qt.KeyboardModifier.ControlModifier)
            QTest.qWait(60)
            assert window.sidebar.sidebar_pages.currentIndex() == index
        QTest.keyClick(window, Qt.Key.Key_F, Qt.KeyboardModifier.ControlModifier)
        search = window.sidebar.search
        wait(lambda: window.focusWidget() is search, "Strg+F")
        QTest.keyClicks(search, "a b")
        QTest.qWait(200)
        assert search.text() == "a b" and window.state["state"] == "Paused"
        search.clear()
        size = window.size()
        QTest.keyClick(window, Qt.Key.Key_M, Qt.KeyboardModifier.ControlModifier)
        assert window.mini
        for width in (420, 760):
            window.resize(width, 120)
            QTest.qWait(100)
            assert window.size().toTuple() == (width, 64), window.size()
            assert window.mini_player.rect().contains(window.mini_player.play.geometry())
            assert window.grab().save(str(output / f"{language}-{scale}-mini-{width}.png"))
        window.toggle_mini()
        QTest.qWait(100)
        assert not window.mini and window.focusWidget() is search
        assert window.size() == size, (window.size(), size)
        assert not errors, errors
        print("OK")
    finally:
        window.close()
        engine.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("language", choices=("de", "en"))
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as work:
        check(args.bundle.resolve(), args.output.resolve(), args.language, Path(work))
