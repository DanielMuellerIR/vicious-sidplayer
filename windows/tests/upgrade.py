"""Erststart, Update und Rückfall einer isolierten Inno-Testinstallation."""

import argparse
import base64
import ctypes
from ctypes import wintypes
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "desktop"))
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "linux" / "tests"))
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
from collection import transfer  # noqa: E402
from vicious_sid.update import REPOSITORY, WindowsUpdater, UpdateError  # noqa: E402


def wait(condition, seconds=30):
    deadline = time.monotonic() + seconds
    while not condition():
        if time.monotonic() > deadline:
            raise TimeoutError(condition)
        time.sleep(0.2)


def close_player(launcher):
    # Nur das sichtbare Fenster des direkten Kindprozesses unseres Starters schließen.
    pid = int(
        subprocess.check_output(
            [
                "powershell.exe",
                "-NoProfile",
                "-Command",
                f'(Get-CimInstance Win32_Process -Filter "ParentProcessId={launcher.pid} AND '
                "Name='ViciousSIDPlayer.exe'" + '").ProcessId',
            ]
        )
    )
    user = ctypes.windll.user32

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def close(hwnd, unused):
        owner = wintypes.DWORD()
        user.GetWindowThreadProcessId(wintypes.HWND(hwnd), ctypes.byref(owner))
        title = ctypes.create_unicode_buffer(256)
        user.GetWindowTextW(wintypes.HWND(hwnd), title, len(title))
        if owner.value == pid and title.value == "Vicious SID Player":
            user.PostMessageW(wintypes.HWND(hwnd), 0x10, 0, 0)
        return True

    threads = subprocess.check_output(
        ["powershell.exe", "-NoProfile", "-Command", f"(Get-Process -Id {pid}).Threads.Id"]
    ).split()
    for thread in threads:
        user.EnumThreadWindows(int(thread), close, 0)
    assert launcher.wait(20) == 0


def check(root, setup, profile, initial):
    # TestInstall hat eine eigene AppId. Niemals eine reguläre Installation ändern.
    assert root.name == "installed" and root.parent == Path.cwd() and not root.is_junction()
    assert setup.name.startswith("ViciousSIDPlayerTest-")
    target = setup.name.split("-")[1]
    launcher = root / "ViciousSIDPlayerLauncher.exe"
    versions = root / "versions"
    state = root / "vicious-install.state"
    old = versions / initial
    bundle = versions / target
    assert (old / "VERSION").read_text().strip() == initial and not bundle.exists()
    assert not (root / "versions").is_junction() and not old.is_junction()
    profile.mkdir()
    os.environ["LOCALAPPDATA"] = str(profile)
    music = profile / "Musik"
    song = music / "Archiv" / "Grüße.sid"
    transfer(old / "bin/vicious-sid-desktop-engine.exe", profile, None, profile / "Sammlung.json")
    original_song = song.read_bytes()
    support = profile / "Vicious SID Player"
    history = support / "listening-history.json"
    initial_notes = json.loads(history.read_bytes())["notes"]
    assert initial_notes
    (support / "desktop-settings.json").write_text(
        json.dumps(dict(version=1, root=str(music), automaticUpdates=False))
    )
    lock = support / "desktop.lock"

    def active(value):
        return state.read_text().splitlines() == ["vicious-install-v1", value, "", ""]

    def start(value):
        process = subprocess.Popen([launcher])
        wait(lambda: active(value) and lock.exists())
        assert subprocess.call([launcher, "vicioussid://play"], timeout=15) == 0
        print("Start und Dateiübergabe", value, flush=True)
        return process

    instance = start(initial)
    key = Ed25519PrivateKey.generate()
    raw = json.dumps(
        dict(
            product="vicious-sid-player",
            schema=2,
            platform="windows",
            arch="x86_64",
            channel="stable",
            version=target,
            size=setup.stat().st_size,
            sha256=hashlib.file_digest(setup.open("rb"), "sha256").hexdigest(),
            url=f"https://github.com/{REPOSITORY}/releases/download/v{target}/ViciousSIDPlayer-{target}-windows-x64.exe",
        )
    ).encode()
    signature = base64.b64encode(key.sign(raw))

    class LocalFeed(WindowsUpdater):
        def download(self, url, destination, limit):
            if url == self.feed:
                destination.write_bytes(raw)
            elif url == self.feed + ".sig":
                destination.write_bytes(signature)
            else:
                assert url == json.loads(raw)["url"]
                shutil.copyfile(setup, destination)
            return destination.stat().st_size

    updater = LocalFeed(old)
    public = old / "update-public-key.txt"
    original = public.read_bytes()
    try:
        try:
            updater.check()
        except UpdateError:
            pass
        else:
            raise AssertionError("Produktivschlüssel akzeptierte Testfeed")
        public.write_bytes(base64.b64encode(key.public_key().public_bytes_raw()))
        ticket = updater.check()
        with (old / "python/python313.dll").open("rb") as dll:
            assert updater.install(ticket) == target
            assert dll.read(2) == b"MZ" and instance.poll() is None
        assert state.read_text().splitlines()[1:] == [initial, target, ""]
        assert subprocess.call([launcher, "vicioussid://pause"], timeout=15) == 0
        print("Setup bei laufender App", target, flush=True)
    finally:
        public.write_bytes(original)
        close_player(instance)
    # Bei einer gesperrten Starter-EXE aktualisiert der Helfer sie nach dem Beenden.
    wait(lambda: launcher.read_bytes() == (bundle / "ViciousLauncherUpdate.exe").read_bytes())
    wait(lambda: not (bundle / "launcher.pending").exists())
    # Zustand nach einem Neustart, der den wartenden Helfer unterbrochen hat.
    (bundle / "launcher.pending").write_text(target)
    # Unterbrechung vor dem atomaren Umbenennen der neuen Zustandsdatei.
    (root / "vicious-install.state.new").write_bytes(b"vicious-install-v1\npartial")
    instance = start(target)
    assert (bundle / "update-public-key.txt").read_bytes() == original
    close_player(instance)
    wait(lambda: not (bundle / "launcher.pending").exists())
    assert launcher.read_bytes() == (bundle / "ViciousLauncherUpdate.exe").read_bytes()
    assert subprocess.call([launcher, "--can-stage", initial, root]) != 0
    # Ein Absturz nach dem Umbenennen, aber vor der Bestätigung von C.
    state.write_bytes(f"vicious-install-v1\n{target}\n\n65534.0.0\n".encode())
    instance = start(target)
    assert (root / "vicious-failed-version").read_text().strip() == "65534.0.0"
    close_player(instance)
    # C stirbt vor der Startbestätigung. Der Starter muss sofort B starten.
    bad = versions / "65535.0.0"
    bad.mkdir()
    # Ein Testprogramm ohne Abhängigkeiten simuliert einen frühen Prozessabbruch.
    shutil.copyfile(
        Path(os.environ["SystemRoot"]) / "System32/where.exe", bad / "ViciousSIDPlayer.exe"
    )
    assert subprocess.call([launcher, "--stage", bad.name]) == 0
    instance = start(target)
    assert (root / "vicious-failed-version").read_text().strip() == bad.name
    close_player(instance)
    shutil.rmtree(bad)
    stored = json.loads(history.read_bytes())
    assert stored["notes"] == initial_notes and stored["events"]
    assert (
        song.read_bytes() == original_song
        and json.loads((support / "desktop-settings.json").read_text())["version"] == 1
    )
    print("OK Rückfall und Downgrade-Schutz")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("setup", type=Path)
    parser.add_argument("--initial", default="1.9.65")
    parser.add_argument("--profile", default="test-profile", type=Path)
    args = parser.parse_args()
    check(Path.cwd() / "installed", args.setup.resolve(), args.profile.resolve(), args.initial)
