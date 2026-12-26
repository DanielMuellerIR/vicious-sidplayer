from __future__ import annotations

from typing import TYPE_CHECKING

from PySide6.QtCore import Qt, QTimer
from PySide6.QtGui import QIcon, QPixmap
from PySide6.QtWidgets import (
    QCheckBox,
    QComboBox,
    QHBoxLayout,
    QLabel,
    QMenu,
    QPushButton,
    QSizePolicy,
    QSlider,
    QVBoxLayout,
    QWidget,
)

from .layout import line, row_widget
from .localization import tr
from .playtime import playtime_text
from .scope import Analysis
from .snapshot import Snapshot
from .widgets import ElidingLabel, FlowLayout, TrackControls, icon, label, tool

if TYPE_CHECKING:
    from .window import PlayerWindow


class TransportPanel(QWidget):
    def __init__(self, window: PlayerWindow) -> None:
        super().__init__(window)
        self.window = window
        self.setObjectName("surface")
        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)
        toolbar = QWidget()
        toolbar.setObjectName("toolbar")
        toolbar.setSizePolicy(QSizePolicy.Policy.Expanding, QSizePolicy.Policy.Fixed)
        flow = FlowLayout(toolbar)
        track = TrackControls()
        t = QHBoxLayout(track)
        t.setContentsMargins(0, 0, 0, 0)
        t.setSpacing(10)
        t.addWidget(label(tr("TITEL:"), 12, True, True))
        self.tune_button = QPushButton(tr("— Auswählen —"))
        self.tune_button.setFixedWidth(150)
        track.tune_menu = self.tune_button
        self.tune_menu = QMenu(self.tune_button)
        self.tune_menu.aboutToShow.connect(self.populate_tune_menu)
        self.tune_button.setMenu(self.tune_menu)
        t.addWidget(self.tune_button)
        open_button = QPushButton(tr("Öffnen…"))
        open_button.clicked.connect(self.window.open_files)
        t.addWidget(open_button)
        self.auto_next = QCheckBox(tr("AUTOMATISCH WEITER"))
        self.auto_next.setChecked(True)
        self.auto_next.toggled.connect(lambda value: self.window.change_setting("autoNext", value))
        t.addWidget(self.auto_next)
        options = tool("settings", tr("Wiedergabeoptionen"), self.window.show_playback, size=20)
        options.setFixedWidth(40)
        options.setProperty("plain", False)
        t.addWidget(options)
        flow.addWidget(track)
        sound, s = row_widget(10)
        self.model_box = QComboBox()
        self.model_box.addItems(["SID: Auto", "6581", "8580"])
        self.model_box.setFixedWidth(110)
        self.model_box.setAccessibleName(tr("SID-Chip-Modell"))
        self.model_box.currentIndexChanged.connect(
            lambda i: self.window.send("model", value=[0, 6581, 8580][i])
        )
        s.addWidget(self.model_box)
        self.clock_box = QComboBox()
        self.clock_box.addItems(["Auto: PAL", "PAL", "NTSC"])
        self.clock_box.setFixedWidth(120)
        self.clock_box.setAccessibleName(tr("C64-Takt"))
        self.clock_box.currentIndexChanged.connect(
            lambda i: self.window.send("clock", value=["auto", "pal", "ntsc"][i])
        )
        s.addWidget(self.clock_box)
        flow.addWidget(sound)
        self.subtune_widget, st = row_widget(8)
        self.sub_prev = tool(
            "previous", tr("Vorheriger Subtune"), lambda: self.window.subtune(-1), "#007aff", 20
        )
        st.addWidget(self.sub_prev)
        self.subtune_label = label("1/1", 12, True)
        st.addWidget(self.subtune_label)
        st.addWidget(
            tool("next", tr("Nächster Subtune"), lambda: self.window.subtune(1), "#007aff", 20)
        )
        flow.addWidget(self.subtune_widget)
        transport, controls = row_widget(12)
        self.transport_buttons = {}
        for name, text, op in [
            ("shuffle", tr("Zufallswiedergabe"), None),
            ("previous", tr("Vorheriger Eintrag der Hörfolge"), "previous"),
            ("back15", tr("15 Sekunden zurück"), None),
            ("play", tr("Abspielen"), "toggle"),
            ("forward30", tr("30 Sekunden vor"), None),
            ("next", tr("Nächster Eintrag der Hörfolge"), "next"),
            ("stop", tr("Stopp"), "stop"),
        ]:
            cb = (
                (lambda checked=False, action=op: self.window.send(action))
                if op
                else {
                    "shuffle": self.window.toggle_shuffle,
                    "back15": lambda: self.window.skip(-15),
                    "forward30": lambda: self.window.skip(30),
                }[name]
            )
            button = tool(name, text, cb, size=20)
            self.transport_buttons[name] = button
            controls.addWidget(button)
        flow.addWidget(transport)
        layout.addWidget(toolbar)
        layout.addWidget(line())
        scrubber, sc = row_widget(12, (16, 8, 16, 8))
        scrubber.setObjectName("scrubber")
        scrubber.setFixedHeight(38)
        self.elapsed = label("0:00", 12, secondary=True)
        self.elapsed.setMinimumWidth(44)
        self.elapsed.setStyleSheet('font-family: "Liberation Mono"; font-size:12px;')
        sc.addWidget(self.elapsed)
        self.seek_slider = QSlider(Qt.Orientation.Horizontal)
        self.seek_slider.setRange(0, 360000)
        self.seek_slider.setAccessibleName(tr("Wiedergabeposition"))
        self.seek_slider.sliderReleased.connect(
            lambda: self.window.send("seek", seconds=self.seek_slider.value() / 1000)
        )
        self.seek_slider.actionTriggered.connect(self.seek_action)
        sc.addWidget(self.seek_slider, 1)
        self.duration = label("6:00", 12, secondary=True)
        self.duration.setMinimumWidth(44)
        self.duration.setStyleSheet('font-family: "Liberation Mono"; font-size:12px;')
        sc.addWidget(self.duration)
        sc.addWidget(label(tr("LAUTST.:"), 12, True, True))
        self.volume = QSlider(Qt.Orientation.Horizontal)
        self.volume.setRange(0, 100)
        self.volume.setValue(100)
        self.volume.setFixedWidth(70)
        self.volume.setAccessibleName(tr("Lautstärke"))
        self.volume.valueChanged.connect(lambda v: self.window.send("volume", value=v / 100))
        sc.addWidget(self.volume)
        layout.addWidget(scrubber)
        layout.addWidget(line())
        loopbar = QWidget()
        loopbar.setObjectName("loopbar")
        self.loopbar = loopbar
        loopbar.setFixedHeight(78)
        lp = QVBoxLayout(loopbar)
        lp.setContentsMargins(16, 8, 16, 8)
        lp.setSpacing(6)
        buttons, br = row_widget(8)
        self.loop_a = QPushButton(tr("A setzen"))
        self.loop_a.clicked.connect(lambda: self.window.send("loopA"))
        self.loop_b = QPushButton(tr("B setzen"))
        self.loop_b.clicked.connect(lambda: self.window.send("loopB"))
        br.addWidget(self.loop_a)
        br.addWidget(self.loop_b)
        self.loop_toggle = QCheckBox("A/B")
        self.loop_toggle.setAccessibleName(tr("A/B-Schleife"))
        self.loop_toggle.clicked.connect(lambda: self.window.send("loopToggle"))
        br.addWidget(self.loop_toggle)
        br.addStretch()
        br.addWidget(
            tool("close", tr("A/B-Marker löschen"), lambda: self.window.send("loopClear"), size=20)
        )
        lp.addWidget(buttons)
        self.loop_label = label("A — · B —", 12, secondary=True)
        self.loop_label.setStyleSheet('font-family: "Liberation Mono"; font-size:12px;')
        lp.addWidget(self.loop_label)
        lp.addWidget(
            label(
                tr("Mindestens 0,25 s. Ein Sprung außerhalb A/B schaltet die Schleife aus."),
                11,
                secondary=True,
            )
        )
        self.loop_status = label(tr("Schleife wird vorbereitet …"), 11, secondary=True)
        self.loop_status.hide()
        lp.addWidget(self.loop_status)
        layout.addWidget(loopbar)
        layout.addWidget(line())
        self.analysis = Analysis(window)
        layout.addWidget(self.analysis, 1)

    def refresh(self, state: Snapshot) -> None:
        title = state.get("title", "—")
        tune_name = state.get("filename", tr("— Auswählen —"))
        self.tune_button.setText(
            self.tune_button.fontMetrics().elidedText(
                tune_name,
                Qt.TextElideMode.ElideRight,
                max(0, self.tune_button.width() - 28),
            )
        )
        self.tune_button.setToolTip(title)
        self.elapsed.setText(playtime_text(state, "elapsed"))
        self.duration.setText(playtime_text(state, "duration"))
        source = {
            "personal": tr("Eigene Vorgabe"),
            "database": tr("HVSC-Datenbank"),
            "embedded": tr("In Datei gespeichert"),
            "computed": tr("Berechnet"),
            "fallback": tr("Standarddauer"),
        }.get(state.get("durationSource"), tr("Standarddauer"))
        self.duration.setToolTip(tr("Songlänge: {source}", source=source))
        if not self.seek_slider.isSliderDown():
            self.seek_slider.blockSignals(True)
            self.seek_slider.setMaximum(round(state.get("duration", 360) * 1000))
            self.seek_slider.setValue(round(state.get("elapsed", 0) * 1000))
            self.seek_slider.blockSignals(False)
        self.seek_slider.setEnabled(bool(state.get("trackID")) and not state.get("seeking"))
        if not self.volume.isSliderDown():
            self.volume.blockSignals(True)
            self.volume.setValue(round(state.get("volume", 1) * 100))
            self.volume.blockSignals(False)
        self.subtune_widget.setVisible(state.get("subtunes", 1) > 1)
        self.subtune_label.setText(f"{state.get('subtune', 0) + 1}/{state.get('subtunes', 1)}")
        self.model_box.blockSignals(True)
        self.model_box.setCurrentIndex({0: 0, 6581: 1, 8580: 2}.get(state.get("model"), 0))
        self.model_box.blockSignals(False)
        self.clock_box.blockSignals(True)
        self.clock_box.setItemText(0, "Auto: " + state.get("clockLabel", "PAL"))
        self.clock_box.setCurrentIndex({"auto": 0, "pal": 1, "ntsc": 2}.get(state.get("clock"), 0))
        self.clock_box.blockSignals(False)
        for name, button in self.transport_buttons.items():
            active = state.get("state") == "Playing"
            draw_name = ("pause" if active else "play") if name == "play" else name
            color = (
                self.window.colors["accent"]
                if name == "shuffle"
                and self.window.settings.get("shuffle")
                or name == "play"
                and active
                else (
                    "#34c759"
                    if name == "play"
                    else "#ff453a"
                    if name == "stop"
                    else self.window.colors["text"]
                )
            )
            button.setIcon(icon(draw_name, color))
            if name == "play":
                text = "Pause" if active else tr("Abspielen")
                button.setAccessibleName(text)
                button.setToolTip(text)
        a, b = state.get("loopA"), state.get("loopB")
        self.loop_label.setText(
            f"A {str(round(a, 2)) + ' s' if a is not None else '—'} · B {str(round(b, 2)) + ' s' if b is not None else '—'}"
        )
        self.loop_toggle.setEnabled(a is not None and b is not None)
        self.loop_toggle.setChecked(state.get("loopEnabled", False))
        preparing = state.get("loopPreparing", False)
        self.loop_status.setVisible(preparing)
        self.loopbar.setFixedHeight(97 if preparing else 78)
        self.loop_a.setEnabled(bool(state.get("trackID")))
        self.loop_b.setEnabled(a is not None)

    def populate_tune_menu(self) -> None:
        self.tune_menu.clear()
        for row in self.window.sidebar.tune_rows:
            self.tune_menu.addAction(
                row["name"],
                lambda checked=False, r=row: self.window.send("select", index=r["index"]),
            )
        if self.window.sidebar.total > 300:
            self.tune_menu.addAction(tr("Weitere Titel: links in der Liste suchen")).setEnabled(
                False
            )

    def seek_action(self, _action: int) -> None:
        if not self.seek_slider.isSliderDown():
            QTimer.singleShot(
                0,
                lambda: self.window.send("seek", seconds=self.seek_slider.sliderPosition() / 1000),
            )


class MiniPlayer(QWidget):
    def __init__(self, window: PlayerWindow) -> None:
        super().__init__(window)
        r = QHBoxLayout(self)
        r.setContentsMargins(16, 12, 16, 12)
        r.setSpacing(14)
        logo = QLabel()
        logo.setPixmap(
            QPixmap(str(window.resources / "AppIcon.png")).scaled(
                34,
                34,
                Qt.AspectRatioMode.KeepAspectRatio,
                Qt.TransformationMode.SmoothTransformation,
            )
        )
        logo.setFixedSize(34, 34)
        r.addWidget(logo)
        titles = QVBoxLayout()
        titles.setSpacing(2)
        self.title = label("Vicious SID Player", 13, True)
        self.composer = ElidingLabel("—")
        self.composer.setObjectName("secondary")
        self.composer.setStyleSheet("font-size:11px;")
        titles.addWidget(self.title)
        titles.addWidget(self.composer)
        r.addLayout(titles, 1)
        self.time = label("0:00 / 6:00", 11, secondary=True)
        self.time.setStyleSheet('font-family: "Liberation Mono"; font-size:11px;')
        r.addWidget(self.time)
        self.play = tool("play", tr("Wiedergabe / Pause"), lambda: window.send("toggle"), size=20)
        r.addWidget(
            tool("previous", tr("Vorheriger Titel"), lambda: window.send("previous"), size=20)
        )
        r.addWidget(self.play)
        r.addWidget(tool("next", tr("Nächster Titel"), lambda: window.send("next"), size=20))
        r.addWidget(tool("mini", tr("Vollansicht"), window.toggle_mini, size=20))

    def refresh(self, state: Snapshot, play_icon: QIcon) -> None:
        title = state.get("title", "—")
        self.composer.setText(state.get("composer", "—"))
        self.time.setText(
            playtime_text(state, "elapsed") + " / " + playtime_text(state, "duration")
        )
        self.play.setIcon(play_icon)
        self.title.setText(
            self.title.fontMetrics().elidedText(
                title, Qt.TextElideMode.ElideRight, max(120, self.parentWidget().width() - 320)
            )
        )
