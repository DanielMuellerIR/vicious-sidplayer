from __future__ import annotations

from pathlib import Path
from . import WINDOWS
from typing import TYPE_CHECKING, Any

from PySide6.QtCore import QModelIndex, QPoint, Qt, QTimer
from PySide6.QtGui import QPixmap
from PySide6.QtWidgets import (
    QComboBox,
    QInputDialog,
    QLabel,
    QLineEdit,
    QListView,
    QListWidget,
    QListWidgetItem,
    QMenu,
    QMessageBox,
    QPushButton,
    QScrollArea,
    QStackedWidget,
    QVBoxLayout,
    QWidget,
)

from .layout import line, row_widget
from .localization import queue_display_name, tr
from .playtime import format_playtime
from .snapshot import Snapshot
from .widgets import (
    ElidingLabel,
    ListeningView,
    Segments,
    TrackDelegate,
    TrackModel,
    TrackView,
    icon,
    label,
    tool,
)

if TYPE_CHECKING:
    from .window import PlayerWindow


class Sidebar(QWidget):
    def __init__(self, window: PlayerWindow) -> None:
        super().__init__(window)
        self.window = window
        self.rows: list[dict[str, Any]] = []
        self.tune_rows: list[dict[str, Any]] = []
        self.total = 0
        self.page = 0
        self.list_signature: Snapshot | None = None
        self.history_signature: Snapshot | None = None
        self.reset_library_scroll = False
        self.search_timer = QTimer(self)
        self.search_timer.setSingleShot(True)
        self.search_timer.setInterval(180)
        self.search_timer.timeout.connect(self.search_now)
        self.setObjectName("sidebar")
        self.setMinimumWidth(180)
        self.setMaximumWidth(600)
        layout = QVBoxLayout(self)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)
        header, h = row_widget(12, (16, 16, 16, 12))
        header.setFixedHeight(77)
        logo = QLabel()
        logo.setPixmap(
            QPixmap(str(self.window.resources / "AppIcon.png")).scaled(
                48,
                48,
                Qt.AspectRatioMode.KeepAspectRatio,
                Qt.TransformationMode.SmoothTransformation,
            )
        )
        logo.setFixedSize(48, 48)
        h.addWidget(logo)
        titles = QVBoxLayout()
        titles.setSpacing(2)
        titles.addWidget(label("Vicious SID Player", 15, True))
        titles.addWidget(
            label(
                tr("Native Windows-App") if WINDOWS else tr("Native Linux-App"), 11, secondary=True
            )
        )
        h.addLayout(titles)
        h.addStretch()
        layout.addWidget(header)
        layout.addWidget(line())
        tabs_widget = QWidget()
        tabs_layout = QVBoxLayout(tabs_widget)
        tabs_layout.setContentsMargins(10, 10, 10, 0)
        self.tabs = Segments(
            [tr("Musik"), tr("Listen"), tr("Folge"), tr("Verlauf")],
            self.change_page,
            symbols=["music-list", "list-box", "queue", "history"],
        )
        self.tabs.setObjectName("library-sidebar-tabs")
        tabs_layout.addWidget(self.tabs)
        layout.addWidget(tabs_widget)
        self.collection = collection = QPushButton(tr("Sammlungsdaten …"))
        collection.setProperty("plain", True)
        collection.setStyleSheet("text-align: left; padding: 6px 12px; font-size: 11px;")
        collection.clicked.connect(self.window.show_collection)
        layout.addWidget(collection)
        self.sidebar_pages = QStackedWidget()
        layout.addWidget(self.sidebar_pages, 1)
        self.build_library_page()
        self.build_lists_page()
        self.build_queue_page()
        self.build_history_page()
        layout.addWidget(line())
        self.metadata_panel = QWidget()
        meta = QVBoxLayout(self.metadata_panel)
        meta.setContentsMargins(12, 12, 12, 12)
        meta.setSpacing(6)
        self.metadata_labels = {}
        for field, title in [
            ("title", tr("TITEL:")),
            ("composer", tr("KOMPONIST:")),
            ("info", "INFO:"),
        ]:
            widget, r = row_widget(4)
            key = label(title, 11, True, secondary=True)
            key.setFixedWidth(80)
            r.addWidget(key)
            value = ElidingLabel("—")
            value.setStyleSheet("font-size:11px;")
            value.setWordWrap(False)
            value.setTextInteractionFlags(Qt.TextInteractionFlag.TextSelectableByMouse)
            r.addWidget(value, 1)
            meta.addWidget(widget)
            self.metadata_labels[field] = value
        self.sub_favorite = QPushButton(tr("Subtune {number} merken", number=1))
        self.sub_favorite.setProperty("plain", True)
        self.sub_favorite.setStyleSheet("text-align:left; font-size:11px;")
        self.sub_favorite.clicked.connect(lambda: self.window.send("subtuneFavorite"))
        meta.addWidget(self.sub_favorite)
        self.stil = QLabel()
        self.stil.setWordWrap(True)
        self.stil.setTextInteractionFlags(Qt.TextInteractionFlag.TextSelectableByMouse)
        self.stil.setStyleSheet("font-size:11px;")
        self.stil_scroll = QScrollArea()
        self.stil_scroll.setWidgetResizable(True)
        self.stil_scroll.setWidget(self.stil)
        self.stil_scroll.setMaximumHeight(140)
        self.stil_scroll.setFrameShape(QScrollArea.Shape.NoFrame)
        self.stil_scroll.hide()
        meta.addWidget(self.stil_scroll)
        self.error = label("", 11)
        self.error.setObjectName("error")
        self.error.setWordWrap(True)
        self.error.hide()
        meta.addWidget(self.error)
        layout.addWidget(self.metadata_panel)

    def build_library_page(self) -> None:
        page = QWidget()
        layout = QVBoxLayout(page)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)
        head, h = row_widget(4, (16, 10, 12, 6))
        self.library_title = label(tr("BIBLIOTHEK"), 11, True, True)
        h.addWidget(self.library_title)
        h.addStretch()
        self.library_controls = []
        self.folder_controls = []
        for name, text, op in [
            ("list", tr("Ordneransicht"), "folders"),
            ("down", tr("Alle Ordner aufklappen"), "expandAll"),
            ("up", tr("Alle Ordner zuklappen"), "collapseAll"),
        ]:
            control = tool(
                name, text, lambda checked=False, action=op: self.window.send(action), size=19
            )
            self.library_controls.append(control)
            if op in ("expandAll", "collapseAll"):
                self.folder_controls.append(control)
                control.hide()
            h.addWidget(control)
        self.favorites_button = tool(
            "star", tr("Nur Favoriten zeigen"), self.toggle_favorites, size=19
        )
        h.addWidget(self.favorites_button)
        clear = tool("trash", tr("Playlist leeren"), lambda: self.window.send("clear"), size=19)
        h.addWidget(clear)
        self.library_controls.extend([self.favorites_button, clear])
        layout.addWidget(head)
        search_wrap = QWidget()
        sw = QVBoxLayout(search_wrap)
        sw.setContentsMargins(12, 0, 12, 6)
        self.search = QLineEdit()
        self.search.setPlaceholderText(tr("Suchen"))
        self.search.setClearButtonEnabled(True)
        self.search.setAccessibleName(tr("Titel oder Ordner suchen"))
        self.search.setFixedHeight(27)
        self.search.textChanged.connect(lambda: self.search_timer.start())
        sw.addWidget(self.search)
        layout.addWidget(search_wrap)
        helpers, hr = row_widget(10, (12, 0, 12, 6))
        self.saved_button = QPushButton(tr("Suchansichten"))
        self.saved_button.setStyleSheet("font-size:11px; padding:0 4px;")
        self.saved_menu = QMenu(self.saved_button)
        self.saved_button.setMenu(self.saved_menu)
        hr.addWidget(self.saved_button, 1)
        help_button = QPushButton(tr("Suchhilfe"))
        help_button.setStyleSheet("font-size:11px; padding:0 4px;")
        help_button.clicked.connect(self.search_help)
        help_button.setFixedWidth(74)
        hr.addWidget(help_button)
        layout.addWidget(helpers)
        actions, ar = row_widget(0, (12, 0, 12, 6))
        selection = QPushButton(tr("Auswahl"))
        selection.setStyleSheet("font-size:11px; text-align:left;")
        selection_menu = QMenu(selection)
        selection_menu.addAction(
            tr("Gesamte Bibliothek abspielen"),
            lambda: self.window.send("queueScope", scope="library"),
        )
        selection_menu.addAction(
            tr("Sichtbare Auswahl abspielen"), lambda: self.window.send("queueSelection")
        )
        selection_menu.addAction(
            tr("Favoriten abspielen"), lambda: self.window.send("queueScope", scope="favorites")
        )
        selection_menu.addSeparator()
        selection_menu.addAction(tr("Sichtbare Auswahl als Hörfolge sichern …"), self.create_list)
        selection_menu.addAction(
            tr("Aktuellen Ordner abspielen"),
            lambda: self.window.send("queueScope", scope="folder"),
        )
        selection.setMenu(selection_menu)
        ar.addWidget(selection)
        layout.addWidget(actions)
        self.query_error = ""
        self.query_status = label("", 10, secondary=True)
        self.query_status.setContentsMargins(12, 0, 12, 4)
        self.query_status.hide()
        layout.addWidget(self.query_status)
        self.track_model = TrackModel(self)
        self.track_view = TrackView(self.window)
        self.track_view.setModel(self.track_model)
        self.track_view.setItemDelegate(TrackDelegate(self.window))
        self.track_view.setVerticalScrollMode(QListView.ScrollMode.ScrollPerPixel)
        self.track_view.setAccessibleName(tr("Bibliothek"))
        self.track_view.setObjectName("track-list")
        self.track_view.clicked.connect(self.select_track)
        self.track_view.activated.connect(self.select_track)
        self.track_view.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self.track_view.customContextMenuRequested.connect(self.track_menu)
        layout.addWidget(self.track_view, 1)
        self.empty = label(tr("Keine Treffer."), 12, secondary=True)
        self.empty.setParent(self.track_view.viewport())
        self.empty.setAlignment(Qt.AlignmentFlag.AlignHCenter)
        self.empty.setGeometry(0, 12, 240, 40)
        self.library_count = label(tr("{total} Titel", total=0), 10, secondary=True)
        self.library_count.setContentsMargins(12, 5, 12, 6)
        self.library_count.hide()
        layout.addWidget(self.library_count)
        self.sidebar_pages.addWidget(page)
        self.favorites_only = False

    def build_lists_page(self) -> None:
        page = QWidget()
        layout = QVBoxLayout(page)
        layout.setContentsMargins(10, 10, 10, 0)
        layout.setSpacing(8)
        head, h = row_widget(6)
        h.addWidget(label(tr("HÖRFOLGEN"), 11, True, True))
        h.addStretch()
        new = QPushButton("+")
        new.setAccessibleName(tr("Neue Hörfolge"))
        new.setToolTip(tr("Neue Hörfolge"))
        new.setFixedWidth(24)
        new.clicked.connect(lambda: self.create_list(empty=True))
        h.addWidget(new)
        layout.addWidget(head)
        self.lists_view = QComboBox()
        self.lists_view.setAccessibleName(tr("Hörfolge"))
        self.lists_view.currentIndexChanged.connect(self.show_list_entries)
        layout.addWidget(self.lists_view)
        self.list_controls = QWidget()
        controls = QVBoxLayout(self.list_controls)
        controls.setContentsMargins(0, 0, 0, 0)
        controls.setSpacing(8)
        row, r = row_widget(8)
        play = QPushButton(tr("Abspielen"))
        play.clicked.connect(lambda: self.list_action("playList"))
        self.list_play = play
        r.addWidget(play)
        r.addStretch()
        rename = QPushButton("✎")
        rename.setFixedWidth(22)
        rename.setAccessibleName(tr("Hörfolge umbenennen"))
        rename.setToolTip(tr("Hörfolge umbenennen"))
        rename.clicked.connect(self.rename_list)
        self.list_rename = rename
        r.addWidget(rename)
        delete = tool(
            "trash", tr("Hörfolge löschen"), lambda: self.list_action("deleteList"), size=22
        )
        r.addWidget(delete)
        controls.addWidget(row)
        append = QPushButton(tr("Aktuellen Subtune hinzufügen"))
        append.clicked.connect(lambda: self.list_action("appendCurrent"))
        self.list_append = append
        controls.addWidget(append)
        self.list_detail = label("", 10, secondary=True)
        self.list_detail.setWordWrap(True)
        controls.addWidget(self.list_detail)
        layout.addWidget(self.list_controls)
        self.list_empty = label(
            tr(
                "Noch keine Hörfolgen\n\nSpeichere eine Auswahl aus der Bibliothek oder lege mit + eine Liste an."
            ),
            11,
            secondary=True,
        )
        self.list_empty.setWordWrap(True)
        layout.addWidget(self.list_empty)
        self.list_entries = ListeningView(self.window)
        self.list_entries.setFrameShape(QListWidget.Shape.NoFrame)
        self.list_entries.setAccessibleName(tr("Einträge der Hörfolge"))
        self.list_entries.itemClicked.connect(self.play_list_entry)
        self.list_entries.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self.list_entries.customContextMenuRequested.connect(self.list_entry_menu)
        layout.addWidget(self.list_entries, 1)
        self.sidebar_pages.addWidget(page)

    def build_queue_page(self) -> None:
        page = QWidget()
        layout = QVBoxLayout(page)
        layout.setContentsMargins(12, 8, 12, 8)
        self.queue_title = label(tr("WARTESCHLANGE"), 11, True, True)
        layout.addWidget(self.queue_title)
        self.queue_name = label("", 13, True)
        layout.addWidget(self.queue_name)
        self.queue_detail = label("", 10, secondary=True)
        layout.addWidget(self.queue_detail)
        controls, c = row_widget(8)
        save = QPushButton(tr("Als Liste sichern"))
        save.clicked.connect(self.save_queue)
        c.addWidget(save)
        c.addStretch()
        c.addWidget(
            tool("stop", tr("Hörfolge beenden"), lambda: self.window.send("queueEnd"), size=22)
        )
        layout.addWidget(controls)
        self.queue_view = ListeningView(self.window, queue=True)
        self.queue_view.setFrameShape(QListWidget.Shape.NoFrame)
        self.queue_view.setAccessibleName(tr("Aktive Hörfolge"))
        self.queue_view.itemClicked.connect(
            lambda item: self.window.send("queuePlay", id=item.data(Qt.ItemDataRole.UserRole)["id"])
        )
        layout.addWidget(self.queue_view, 1)
        self.sidebar_pages.addWidget(page)

    def build_history_page(self) -> None:
        page = QWidget()
        layout = QVBoxLayout(page)
        layout.setContentsMargins(12, 10, 12, 0)
        layout.setSpacing(8)
        header, h = row_widget(8)
        h.addWidget(label(tr("VERLAUF"), 11, True, True))
        h.addStretch()
        manage = QPushButton("⋯")
        manage.setAccessibleName(tr("Verlauf verwalten"))
        manage.setToolTip(tr("Verlauf verwalten"))
        manage.setFixedWidth(24)
        menu = QMenu(manage)
        menu.addAction(
            tr("Noch nie gehört"),
            lambda: (self.focus_search(), self.search.setText("heard:never")),
        )
        menu.addAction(tr("Verlauf leeren …"), self.clear_history)
        manage.setMenu(menu)
        h.addWidget(manage)
        layout.addWidget(header)
        controls, c = row_widget(8)
        self.bookmark_button = QPushButton(tr("Marke"))
        self.bookmark_button.clicked.connect(self.add_bookmark)
        c.addWidget(self.bookmark_button)
        self.note_button = QPushButton(tr("Notiz"))
        notes = QMenu(self.note_button)
        notes.addAction(tr("Notiz zum Subtune"), lambda: self.edit_note(False))
        notes.addAction(tr("Notiz zur Datei"), lambda: self.edit_note(True))
        self.note_button.setMenu(notes)
        c.addWidget(self.note_button)
        c.addStretch()
        layout.addWidget(controls)
        self.history_tabs = Segments(
            [tr("Hören"), tr("Marken"), tr("Notizen")], lambda i: self.show_history(i)
        )
        layout.addWidget(self.history_tabs)
        self.history_view = QListWidget()
        self.history_view.setFrameShape(QListWidget.Shape.NoFrame)
        self.history_view.setWordWrap(True)
        self.history_view.setStyleSheet("background:transparent; border:0;")
        self.history_view.setAccessibleName(tr("Hörverlauf und Lesezeichen"))
        self.history_view.itemDoubleClicked.connect(self.play_history_item)
        self.history_view.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
        self.history_view.customContextMenuRequested.connect(self.history_menu)
        layout.addWidget(self.history_view, 1)
        layout.addWidget(label(tr("Bis zu 2.000 Wiedergaben · 180 Tage"), 10, secondary=True))
        self.sidebar_pages.addWidget(page)
        self.history_page = 0

    def refresh_progress(self, value: Snapshot) -> None:
        status = self.query_error or (
            tr(
                "Metadaten: {indexed}/{total}",
                indexed=value.get("indexed", 0),
                total=value.get("total", 0),
            )
            if value.get("indexing")
            else ""
        )
        self.query_status.setText(status)
        self.query_status.setVisible(bool(status))

    def refresh(self, state: Snapshot, old_state: Snapshot) -> None:
        if any(state.get(key) != old_state.get(key) for key in ("indexing", "indexed", "total")):
            self.refresh_progress(state)
        for key, value in self.metadata_labels.items():
            value.setText(state.get(key, "—"))
        number = state.get("subtune", 0) + 1
        favorite = state.get("subtuneFavorite")
        text = (
            tr("Subtune {number} gemerkt", number=number)
            if favorite
            else tr("Subtune {number} merken", number=number)
        )
        self.sub_favorite.setText(text)
        self.sub_favorite.setIcon(
            icon("filled-star" if favorite else "star", self.window.colors["secondary"], 12)
        )
        self.sub_favorite.setAccessibleName(text)
        self.sub_favorite.setVisible(bool(state.get("trackID")))
        if state.get("stil") != old_state.get("stil"):
            self.stil.setText(
                "STIL\n"
                + "\n\n".join(
                    f"{field['label']}\n{field['value']}" for field in state.get("stil", [])
                )
            )
            self.stil_scroll.setVisible(bool(state.get("stil")))
        self.library_title.setText(tr("BIBLIOTHEK") + ("  ◌" if state.get("scanning") else ""))
        if state.get("error"):
            self.show_error(state["error"])
        elif self.error.isVisible():
            self.error.hide()
        if state.get("trackID") != old_state.get("trackID"):
            self.track_view.viewport().update()
        self.bookmark_button.setEnabled(bool(state.get("trackID")))
        self.note_button.setEnabled(bool(state.get("trackID")))
        doc = state.get("listening", {})
        if doc != self.list_signature:
            self.list_signature = doc
            self.refresh_lists(doc)
        history = state.get("history", {})
        if history != self.history_signature:
            self.history_signature = history
            if self.page == 3:
                self.show_history(self.history_page)

    def show_error(self, message: str) -> None:
        self.error.setText(message)
        self.error.show()

    def refresh_library(self, value: Snapshot) -> None:
        scroll = self.track_view.verticalScrollBar().value()
        self.rows = value.get("rows", [])
        self.tune_rows = value.get("tunes", [])
        self.total = value.get("count", 0)
        self.track_model.replace(self.rows)
        self.track_view.verticalScrollBar().setValue(0 if self.reset_library_scroll else scroll)
        self.reset_library_scroll = False
        for control in self.library_controls:
            control.setVisible(self.total > 0)
        for control in self.folder_controls:
            control.setVisible(self.total > 0 and value.get("folders", False))
        self.empty.setVisible(self.total == 0)
        visible = value.get("visible", self.total)
        self.library_count.setText(
            tr("{visible} / {total} Titel", visible=visible, total=self.total)
            if visible != self.total
            else tr("1 Titel")
            if self.total == 1
            else tr("{total} Titel", total=self.total)
        )
        self.query_error = value.get("queryError", "")
        self.refresh_progress(value)
        self.saved_menu.clear()
        self.saved_menu.addAction(tr("Aktuelle Suche sichern …"), self.save_search)
        for search in value.get("saved", {}).get("searches", []):
            self.saved_menu.addAction(
                search["name"], lambda checked=False, s=search: self.restore_search(s)
            )

    def select_track(self, index: QModelIndex) -> None:
        row = index.data(Qt.ItemDataRole.UserRole)
        if row.get("folderRow"):
            self.window.send("expand", id=row["id"])
        else:
            self.window.send("select", index=row["index"])

    def track_menu(self, point: QPoint) -> None:
        index = self.track_view.indexAt(point)
        if not index.isValid():
            return
        row = index.data(Qt.ItemDataRole.UserRole)
        if row.get("folderRow"):
            return
        menu = QMenu(self.window)
        menu.addAction(
            tr("Als Nächstes"), lambda: self.window.send("enqueueNext", trackID=row["id"])
        )
        lists = menu.addMenu(tr("Zu Hörfolge hinzufügen"))
        for value in self.window.state.get("listening", {}).get("lists", []):
            lists.addAction(
                self.list_name(value),
                lambda checked=False, v=value: self.window.send(
                    "appendTrack", id=v["id"], trackID=row["id"]
                ),
            )
        menu.addAction(
            tr("Neue Hörfolge mit diesem Titel …"),
            lambda: self.create_list(track_id=row["id"]),
        )
        menu.addAction(
            tr("Favorit entfernen") if row.get("favorite") else tr("Als Favorit merken"),
            lambda: self.window.send("favorite", id=row["id"]),
        )
        menu.addAction(
            tr("Abspielen"),
            lambda: (self.window.send("select", index=row["index"]), self.window.send("play")),
        )
        menu.exec(self.track_view.viewport().mapToGlobal(point))

    def search_now(self) -> None:
        self.reset_library_scroll = True
        self.window.send("library", query=self.search.text(), favoritesOnly=self.favorites_only)

    def toggle_favorites(self) -> None:
        self.favorites_only = not self.favorites_only
        self.favorites_button.setIcon(
            icon("star", "#ffcc00" if self.favorites_only else self.window.colors["secondary"])
        )
        self.search_now()

    def search_help(self) -> None:
        QMessageBox.information(
            self.window,
            tr("Suchhilfe"),
            tr(
                'Wörter durchsuchen Dateiname, Ordner und Metadaten.\n\nFelder: title:, author:, released:, chips:, model:\nDauer von Subtune 1: min:1:00 max:3:00\nHörstatus: heard:never heard:yes heard:unknown\nUnbekannt: duration:unknown model:unknown metadata:unknown\n\nBegriffe gelten zusammen. Leerzeichen: author:"Rob Hubbard"'
            ),
        )

    def save_search(self) -> None:
        name, ok = QInputDialog.getText(self.window, tr("Suchansicht sichern"), "Name")
        if ok and name.strip():
            self.window.send("saveSearch", name=name)

    def restore_search(self, search: Snapshot) -> None:
        self.search.setText(search["query"])
        self.favorites_only = search["favoritesOnly"]
        self.search_now()

    def change_page(self, index: int) -> None:
        self.page = index
        self.sidebar_pages.setCurrentIndex(index)
        if index == 3:
            self.show_history(self.history_page)

    def focus_search(self) -> None:
        self.change_page(0)
        self.tabs.select(0)
        self.search.setFocus()
        self.search.selectAll()

    def refresh_lists(self, doc: Snapshot) -> None:
        selected = self.lists_view.currentData()
        selected_id = selected["id"] if selected else None
        self.lists_view.blockSignals(True)
        self.lists_view.clear()
        for value in doc.get("lists", []):
            self.lists_view.addItem(self.list_name(value), value)
        for index in range(self.lists_view.count()):
            if self.lists_view.itemData(index)["id"] == selected_id:
                self.lists_view.setCurrentIndex(index)
        self.lists_view.blockSignals(False)
        self.lists_view.setVisible(self.lists_view.count() > 0)
        self.list_controls.setVisible(self.lists_view.count() > 0)
        self.list_empty.setVisible(self.lists_view.count() == 0)
        queue = doc.get("queue") or {}
        current = queue.get("currentID")
        selected = self.queue_view.currentItem()
        selected_id = selected.data(Qt.ItemDataRole.UserRole)["id"] if selected else None
        self.queue_view.clear()
        self.queue_name.setText(queue_display_name(queue))
        items = queue.get("items", [])
        position = next((i + 1 for i, value in enumerate(items) if value["id"] == current), 0)
        self.queue_detail.setText(
            f"{position} / {len(items)} · "
            + (tr("Zufall") if queue.get("shuffled") else tr("Reihenfolge"))
            if items
            else tr("Starte eine Auswahl in der Bibliothek oder eine gespeicherte Liste.")
        )
        for entry in queue.get("items", []):
            item = QListWidgetItem(
                ("▶ " if entry["id"] == current else "") + self.entry_title(entry)
            )
            item.setData(Qt.ItemDataRole.UserRole, entry)
            self.queue_view.addItem(item)
            if entry["id"] == selected_id:
                self.queue_view.setCurrentItem(item)
        self.show_list_entries()

    def list_name(self, entry: Snapshot) -> str:
        if entry.get("kind") == "subtuneFavorites" and entry["name"] in (
            "Lieblings-Subtunes",
            "Favorite subtunes",
        ):
            return tr("Lieblings-Subtunes")
        return entry["name"]

    def entry_title(self, entry: Snapshot) -> str:
        return (
            Path(entry["trackID"]).stem
            + "\n"
            + (
                f"Subtune {entry['subtune'] + 1}"
                if entry.get("subtune") is not None
                else tr("Alle Subtunes")
            )
        )

    def show_list_entries(self) -> None:
        selected = self.list_entries.currentItem()
        selected_id = selected.data(Qt.ItemDataRole.UserRole)["id"] if selected else None
        self.list_entries.clear()
        current = self.lists_view.currentData()
        if current:
            same_library = current.get("libraryID") == self.window.state.get("activeLibraryID")
            self.list_play.setEnabled(same_library)
            self.list_append.setEnabled(same_library and bool(self.window.state.get("trackID")))
            self.list_entries.setEnabled(same_library)
            self.list_rename.setVisible(current.get("kind") == "regular")
            entries = current.get("entries", [])
            self.list_detail.setText(
                tr("1 Eintrag · Änderungen gelten beim nächsten Start")
                if len(entries) == 1
                else tr(
                    "{count} Einträge · Änderungen gelten beim nächsten Start", count=len(entries)
                )
            )
            for entry in entries:
                item = QListWidgetItem(self.entry_title(entry))
                item.setData(Qt.ItemDataRole.UserRole, entry)
                self.list_entries.addItem(item)
                if entry["id"] == selected_id:
                    self.list_entries.setCurrentItem(item)

    def play_list_entry(self, item: QListWidgetItem) -> None:
        current = self.lists_view.currentData()
        if current:
            self.window.send(
                "playList",
                id=current["id"],
                entryID=item.data(Qt.ItemDataRole.UserRole)["id"],
            )

    def list_entry_menu(self, point: QPoint) -> None:
        item = self.list_entries.itemAt(point)
        current = self.lists_view.currentData()
        if not item or not current:
            return
        entry = item.data(Qt.ItemDataRole.UserRole)
        args = dict(id=entry["id"], listID=current["id"])
        menu = QMenu(self.window)
        menu.addAction(tr("Nach oben"), lambda: self.window.send("listMove", offset=-1, **args))
        menu.addAction(tr("Nach unten"), lambda: self.window.send("listMove", offset=1, **args))
        menu.addAction(tr("Entfernen"), lambda: self.window.send("listRemove", **args))
        menu.addSeparator()
        menu.addAction(
            tr("Alle Subtunes"), lambda: self.window.send("listSubtune", value=None, **args)
        )

        def choose_subtune():
            value, ok = QInputDialog.getInt(
                self.window,
                tr("Subtune auswählen"),
                tr("Subtune (ab 1)"),
                (entry.get("subtune") or 0) + 1,
                1,
                256,
            )
            if ok:
                self.window.send("listSubtune", value=value - 1, **args)

        menu.addAction(tr("Subtune auswählen …"), choose_subtune)
        menu.exec(self.list_entries.mapToGlobal(point))

    def list_action(self, op: str, **values: Any) -> None:
        current = self.lists_view.currentData()
        if current:
            if (
                op == "deleteList"
                and QMessageBox.question(
                    self.window,
                    tr("Liste löschen?"),
                    tr("Die gespeicherte Hörfolge löschen? Die Musikdateien bleiben erhalten."),
                )
                != QMessageBox.StandardButton.Yes
            ):
                return
            self.window.send(op, id=current["id"], **values)

    def queue_action(self, op: str, **values: Any) -> None:
        item = self.queue_view.currentItem()
        if item:
            self.window.send(op, id=item.data(Qt.ItemDataRole.UserRole)["id"], **values)

    def create_list(self, empty: bool = False, track_id: str | None = None) -> None:
        name, ok = QInputDialog.getText(
            self.window,
            tr("Neue Hörfolge") if empty else tr("Auswahl als Hörfolge sichern"),
            "Name",
        )
        if ok and name.strip():
            values = dict(name=name, empty=empty)
            if track_id:
                values["trackID"] = track_id
            self.window.send("createList", **values)

    def rename_list(self) -> None:
        current = self.lists_view.currentData()
        if current:
            name, ok = QInputDialog.getText(
                self.window, tr("Hörfolge umbenennen"), "Name", text=current["name"]
            )
            if ok and name.strip():
                self.list_action("renameList", name=name)

    def save_queue(self) -> None:
        name, ok = QInputDialog.getText(self.window, tr("Hörfolge sichern"), "Name")
        if ok and name.strip():
            self.window.send("saveQueue", name=name)

    def show_history(self, index: int) -> None:
        scroll = self.history_view.verticalScrollBar().value() if self.history_page == index else 0
        selected = self.history_view.currentItem()
        selected_id = selected.data(Qt.ItemDataRole.UserRole)["id"] if selected else None
        self.history_page = index
        self.history_view.clear()
        doc = self.window.state.get("history", {})
        key = ["events", "bookmarks", "notes"][index]
        for entry in reversed(doc.get(key, [])):
            ref = entry["reference"]
            title = entry.get("title") or entry.get("name") or Path(ref["trackID"]).stem
            text = (
                f"{title}\nSubtune {(ref.get('subtune') or 0) + 1} · {format_playtime(entry.get('lastPosition', entry.get('position', 0)))}"
                if index < 2
                else f"{title}\n{entry.get('text', '')}"
            )
            item = QListWidgetItem(text)
            item.setData(Qt.ItemDataRole.UserRole, entry)
            self.history_view.addItem(item)
            if entry["id"] == selected_id:
                self.history_view.setCurrentItem(item)
        self.history_view.verticalScrollBar().setValue(scroll)

    def play_history_item(self, item: QListWidgetItem) -> None:
        entry = item.data(Qt.ItemDataRole.UserRole)
        ref = entry["reference"]
        self.window.send(
            "playReference",
            reference=ref,
            position=entry.get("position", entry.get("lastPosition", 0)),
        )

    def edit_note(self, file: bool = False) -> None:
        target = dict(self.window.state.get("personalReference") or {})
        if file:
            target.pop("subtune", None)
        ref_id, sub = target.get("trackID"), target.get("subtune")
        note = next(
            (
                n["text"]
                for n in self.window.state.get("history", {}).get("notes", [])
                if n["reference"]["trackID"] == ref_id
                and n["reference"].get("subtune") == (None if file else sub)
            ),
            "",
        )
        text, ok = QInputDialog.getMultiLineText(
            self.window,
            tr("Notiz zur Datei") if file else tr("Notiz zum Subtune"),
            self.window.state.get("title", ""),
            note,
        )
        if ok:
            self.window.send("noteReference", text=text, reference=target)

    def add_bookmark(self) -> None:
        target = dict(self.window.state.get("personalReference") or {})
        position = self.window.state.get("elapsed", 0)
        name, ok = QInputDialog.getText(
            self.window,
            tr("Lesezeichen"),
            tr("Position {time}", time=format_playtime(position)),
            text=self.window.state.get("title", ""),
        )
        if ok and name.strip():
            self.window.send("bookmark", name=name, reference=target, position=position)

    def history_menu(self, point: QPoint) -> None:
        item = self.history_view.itemAt(point)
        if not item:
            return
        entry = item.data(Qt.ItemDataRole.UserRole)
        reference = entry["reference"]
        menu = QMenu(self.window)
        menu.addAction(
            tr("Abspielen"),
            lambda: self.window.send(
                "playReference",
                reference=reference,
                position=0,
            ),
        )
        if self.history_page != 2:
            menu.addAction(
                tr(
                    "Ab {time}",
                    time=format_playtime(entry.get("position", entry.get("lastPosition", 0))),
                ),
                lambda: self.play_history_item(item),
            )
        if self.history_page == 1:
            menu.addAction(
                tr("Lesezeichen löschen"),
                lambda: self.window.send("removeBookmark", id=entry["id"]),
            )
        if self.history_page == 2:

            def edit():
                text, ok = QInputDialog.getMultiLineText(
                    self.window,
                    tr("Persönliche Notiz"),
                    Path(reference["trackID"]).stem,
                    entry.get("text", ""),
                )
                if ok:
                    self.window.send("noteReference", reference=reference, text=text)

            menu.addAction(tr("Bearbeiten"), edit)
        menu.exec(self.history_view.mapToGlobal(point))

    def clear_history(self) -> None:
        if (
            QMessageBox.question(
                self.window,
                tr("Hörverlauf leeren"),
                tr(
                    "Den Hörverlauf und die Kennzeichnung „schon gehört“ zurücksetzen? Lesezeichen und Notizen bleiben erhalten."
                ),
            )
            == QMessageBox.StandardButton.Yes
        ):
            self.window.send("clearHistory")
