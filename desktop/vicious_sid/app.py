"""Desktop-Start, lokale Dateiübergabe und genau ein Fenster je Profil."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import tempfile

from PySide6.QtCore import QLockFile, QStandardPaths, Qt, QTimer, QUrl
from PySide6.QtNetwork import QLocalServer, QLocalSocket
from PySide6.QtWidgets import QApplication, QMessageBox

from . import WINDOWS
from .bridge import Engine
from .localization import configure_qt_language, tr
from .window import PlayerWindow

MAX_REQUEST = 1024 * 1024


def normalize_files(files):
    result = []
    for value in files:
        url = QUrl(value)
        if url.scheme() == "vicioussid":
            result.append(value)
        elif url.isLocalFile():
            result.append(url.toLocalFile())
        elif Path(value).is_absolute() or not url.scheme():
            # Unter Windows sieht QUrl in einem Laufwerksbuchstaben ein Schema.
            result.append(str(Path(value).resolve()))
    return result


def forward_legacy(name, files):
    """Linux vor der Profilsperre las dieselbe JSON-Zeile ohne Bestätigung."""
    socket = QLocalSocket()
    socket.connectToServer(name)
    if not socket.waitForConnected(300):
        if socket.error() in (
            QLocalSocket.LocalSocketError.ServerNotFoundError,
            QLocalSocket.LocalSocketError.ConnectionRefusedError,
        ):
            return None
        return False
    packet = (json.dumps(files) + "\n").encode()
    if len(packet) > MAX_REQUEST or socket.write(packet) != len(packet):
        return False
    deadline = time.monotonic() + 1
    while socket.bytesToWrite():
        remaining = deadline - time.monotonic()
        if remaining <= 0 or not socket.waitForBytesWritten(max(1, int(remaining * 1000))):
            return False
    socket.disconnectFromServer()
    return True


def forward(name, files):
    packet = (json.dumps(files) + "\n").encode()
    if len(packet) > MAX_REQUEST:
        return False
    deadline = time.monotonic() + 6
    while time.monotonic() < deadline:
        socket = QLocalSocket()
        socket.connectToServer(name)
        if socket.waitForConnected(250):
            if socket.write(packet) != len(packet):
                return False
            socket.flush()
            # Eine Antwort kann bereits vor waitForReadyRead eintreffen.
            # Bei einer verlorenen Bestätigung keinen Befehl doppelt senden.
            until = time.monotonic() + 5
            while not socket.canReadLine():
                remaining = int((until - time.monotonic()) * 1000)
                if (
                    remaining <= 0
                    or socket.state() == QLocalSocket.LocalSocketState.UnconnectedState
                ):
                    return False
                socket.waitForReadyRead(remaining)
            accepted = bytes(socket.readLine()) == b"ok\n"
            socket.disconnectFromServer()
            return accepted
        time.sleep(0.05)
    return False


def run():
    base = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(
        description=tr("Vicious SID Player für Windows")
        if WINDOWS
        else tr("Vicious SID Player für Linux")
    )
    parser.add_argument("files", nargs="*")
    parser.add_argument("--engine", default=str(base / "bin" / "vicious-sid-desktop-engine"))
    parser.add_argument("--support-dir")
    parser.add_argument("--root")
    parser.add_argument("--ipc-only", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args()
    if args.preview and (not WINDOWS or len(args.files) != 1 or args.self_test):
        parser.error("--preview FILE.sid")
    temporary = None
    if args.self_test or args.preview:
        temporary = tempfile.TemporaryDirectory(prefix="vicious-player-")
        args.support_dir = str(Path(temporary.name) / "profile")
        args.root = str(Path(temporary.name) / "music")
        Path(args.root).mkdir()
        if args.self_test:
            args.files = []
    if not WINDOWS:
        QApplication.setAttribute(Qt.ApplicationAttribute.AA_DontUseNativeDialogs)
    app = QApplication(sys.argv[:1])
    configure_qt_language(app)
    app.setApplicationName("Vicious SID Player")
    app.setOrganizationName("ViciousSIDPlayer")
    app.setDesktopFileName("vicious-sid-player")
    app.setStyle("Fusion")
    data_home = (
        Path(os.environ["LOCALAPPDATA"])
        if WINDOWS
        else Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    )
    support = Path(args.support_dir or data_home / "Vicious SID Player")
    try:
        support = support.expanduser().resolve()
        support.mkdir(parents=True, exist_ok=True)
    except OSError as error:
        if not (args.self_test or args.ipc_only):
            QMessageBox.critical(
                None,
                "Vicious SID Player",
                tr("Der Profilordner ist nicht verfügbar.") + f"\n{support}\n{error}",
            )
        return 1
    lock_path = data_home / "vicious-preview.lock" if args.preview else support / "desktop.lock"
    identity = os.path.normcase(str(lock_path if args.preview else support)).encode()
    server_name = "vicious-sid-" + hashlib.sha256(identity).hexdigest()[:24]
    files = normalize_files(args.files)
    # Windows erlaubt mehrere Server mit identischem Pipe-Namen.
    lock = QLockFile(str(lock_path))
    lock.setStaleLockTime(0)
    if args.ipc_only or not lock.tryLock(0):
        return 0 if forward(server_name, files) else 1
    if not WINDOWS:
        handed_off = forward_legacy(server_name, files)
        if handed_off is not None:
            return 0 if handed_off else 1
    elif not (args.self_test or args.preview) and (base / "launcher.pending").is_file():
        # Ein Neustart kann den vom Setup gestarteten Helfer beim Warten beenden.
        # Die neue Paket-App erkennt das auch mit einem älteren Starter.
        try:
            subprocess.Popen(
                [str(base / "ViciousLauncherUpdate.exe"), "--finish-launcher"],
                cwd=base,
                close_fds=True,
            )
        except OSError:
            pass  # Marker bleibt für den nächsten Start erhalten.
    server = QLocalServer()
    server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
    arguments = ["--support-dir", str(support)]
    if args.root:
        arguments += ["--root", args.root]
    elif WINDOWS and not (support / "desktop-settings.json").exists():
        music = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.MusicLocation)
        if music:
            arguments += ["--root", str(Path(music) / "Vicious SID Player")]
    engine = Engine(args.engine, arguments)
    version_file = base / "VERSION"
    version = version_file.read_text().strip() if version_file.exists() else "development"
    if args.preview:
        from .preview import Preview

        window = Preview(engine, base / "resources")
    else:
        window = PlayerWindow(engine, base / "resources", version)

    def open_arguments(values):
        if args.preview:
            window.open_files(values)
            return
        paths = []
        for value in values:
            if QUrl(value).scheme() == "vicioussid":
                engine.send("remote", url=value)
            else:
                paths.append(value)
        if paths:
            engine.send("open", paths=paths)

    def connect():
        client = server.nextPendingConnection()
        client.setReadBufferSize(MAX_REQUEST + 1)
        client.disconnected.connect(client.deleteLater)
        timeout = QTimer(client)
        timeout.setSingleShot(True)
        timeout.timeout.connect(client.abort)
        timeout.start(6500)

        def read():
            if client.bytesAvailable() > MAX_REQUEST:
                client.abort()
                return
            if not client.canReadLine():
                return
            client.readyRead.disconnect(read)
            try:
                values = json.loads(bytes(client.readLine()))
                if not isinstance(values, list) or not all(isinstance(v, str) for v in values):
                    client.abort()
                    return
                open_arguments(normalize_files(values))
                if window.isMinimized():
                    window.showNormal()
                window.raise_()
                window.activateWindow()
                # Der Absender schließt nach dem Lesen. Frühes Trennen am
                # Server kann die Antwort in einer Windows-Pipe verwerfen.
                client.write(b"ok\n")
                client.flush()
            except (ValueError, OSError):
                client.abort()

        client.readyRead.connect(read)
        if client.bytesAvailable():
            read()

    # Erst lauschen, wenn das Fenster fertig ist. Der Konstruktor kann
    # Qt-Ereignisse verarbeiten und sonst das erste newConnection verlieren.
    server.newConnection.connect(connect)
    QLocalServer.removeServer(server_name)
    if not server.listen(server_name):
        QMessageBox.critical(
            None,
            "Vicious SID Player",
            tr("Die lokale App-Verbindung konnte nicht geöffnet werden."),
        )
        return 1
    if files:
        engine.ready.connect(lambda data: open_arguments(files))
    if not args.preview:
        app.styleHints().colorSchemeChanged.connect(
            lambda scheme: (
                window.apply_appearance()
                if window.settings.get("theme", "auto") == "auto"
                else None
            )
        )
    window.show()
    if args.preview:
        integration = None
    elif WINDOWS:
        from .windows import WindowsIntegration

        integration = WindowsIntegration(window)
    else:
        from .mpris import MPRIS

        integration = MPRIS(window)
    if args.self_test:
        # Der Test bestätigt erst einen vollständigen Zustandsaustausch.
        def verify_start(state):
            if window.isVisible() and "state" in state and window.windowIcon().isNull() is False:
                app.exit(0 if app.property("viciousFontsLoaded") else 4)

        engine.stateChanged.connect(verify_start)
        engine.failed.connect(lambda *_: app.exit(2))
        QTimer.singleShot(15000, lambda: app.exit(3))
    result = app.exec()
    if integration:
        integration.close()
    engine.close()
    server.close()
    lock.unlock()
    if temporary:
        temporary.cleanup()
    return result


if __name__ == "__main__":
    sys.exit(run())
