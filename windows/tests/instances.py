"""Parallele Starts und Zeitlimit einer hängenden zweiten Verbindung prüfen."""

import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

from PySide6.QtCore import QCoreApplication
from PySide6.QtNetwork import QLocalServer

sys.path.insert(0, str(Path(__file__).resolve().parent))
from upgrade import close_player, wait  # noqa: E402


def check(launcher, profile):
    os.environ["LOCALAPPDATA"] = str(profile)
    music = profile / "Music"
    music.mkdir()
    support = profile / "Vicious SID Player"
    support.mkdir()
    (support / "desktop-settings.json").write_text(
        json.dumps(dict(version=1, root=str(music), automaticUpdates=False))
    )
    for attempt in range(10):
        pair = [subprocess.Popen([launcher]), subprocess.Popen([launcher, "vicioussid://stop"])]
        wait(lambda: any(p.poll() is not None for p in pair), 20)
        (winner,) = [p for p in pair if p.poll() is None]
        try:
            assert sorted(p.returncode for p in pair if p.returncode is not None) == [0], attempt
            assert (support / "desktop.lock").is_file()
            assert subprocess.call([launcher, "--engine", "unzulässig"], timeout=8) == 2
        finally:
            close_player(winner)
    print("OK Doppelstarts und Optionsgrenze", flush=True)

    # Ohne Ereignisschleife kann der Testserver keine Bestätigung versenden.
    app = QCoreApplication([])
    server = QLocalServer(app)
    identity = os.path.normcase(str(support.resolve())).encode()
    assert server.listen("vicious-sid-" + hashlib.sha256(identity).hexdigest()[:24])
    try:
        version = (launcher.parent / "vicious-install.state").read_text().splitlines()[1]
        host = launcher.parent / "versions" / version / "ViciousSIDPlayer.exe"
        start = time.monotonic()
        result = subprocess.call([host, "--ipc-only"], timeout=15)
        assert result == 1 and time.monotonic() - start >= 4
    finally:
        server.close()
    print("OK Zeitlimit bei fehlender Bestätigung")


if __name__ == "__main__":
    root = Path.cwd() / "installed"
    assert not root.is_junction() and (root / "vicious-install.state").is_file()
    with tempfile.TemporaryDirectory() as work:
        check(root / "ViciousSIDPlayerLauncher.exe", Path(work))
