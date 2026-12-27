"""Signierte GitHub-Vollupdates für die bestehende Benutzerinstallation."""

import base64
import hashlib
import importlib.util
import json
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shutil
import subprocess
import sysconfig
import tarfile
import tempfile
import time
import urllib.parse
import urllib.request
from . import WINDOWS
from .localization import tr

REPOSITORY = "DanielMuellerIR/vicious-sidplayer"
FEED = "https://danielmuellerir.github.io/vicious-sidplayer/linux/stable.json"
MAX_PACKAGE = 512 * 1024 * 1024


class UpdateError(Exception):
    pass


def version(value):
    if not isinstance(value, str) or not re.fullmatch(r"[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}", value):
        raise UpdateError(tr("Ungültige Update-Version."))
    return tuple(map(int, value.split(".")))


def require_https(url):
    parts = urllib.parse.urlsplit(url)
    if (
        parts.scheme != "https"
        or parts.username
        or parts.password
        or parts.port not in (None, 443)
        or parts.fragment
        or parts.hostname
        not in {
            "github.com",
            "release-assets.githubusercontent.com",
            "objects.githubusercontent.com",
            "danielmuellerir.github.io",
        }
    ):
        raise UpdateError(tr("Unzulässige Updatequelle."))


class Redirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, url):
        require_https(url)
        return super().redirect_request(request, fp, code, message, headers, url)


class SignedUpdater:
    def __init__(self, bundle, cancel=None, progress=None):
        self.bundle = Path(bundle).resolve()
        self.cancel = cancel or (lambda: False)
        self.progress = progress or (lambda current, total: None)
        self.opener = urllib.request.build_opener(Redirects())

    def check_cancelled(self):
        if self.cancel():
            raise UpdateError(tr("Aktualisierung abgebrochen."))

    def download(self, url, destination, limit):
        require_https(url)
        request = urllib.request.Request(url, headers={"User-Agent": "ViciousSIDPlayer-Updater/1"})
        size = 0
        deadline = time.monotonic() + 600
        with self.opener.open(request, timeout=20) as response:
            length = response.headers.get("Content-Length")
            total = limit
            if length is not None:
                try:
                    length = length.strip(" \t")
                    if not re.fullmatch(r"[0-9]+", length):
                        raise ValueError(length)
                    total = int(length)
                except ValueError as error:
                    raise UpdateError(
                        tr("Der Update-Server hat eine ungültige Download-Größe angegeben.")
                    ) from error
                if total > limit:
                    raise UpdateError(tr("Update-Download ist zu groß."))
            with Path(destination).open("xb") as output:
                while True:
                    self.check_cancelled()
                    if time.monotonic() > deadline:
                        raise UpdateError(tr("Zeitlimit beim Update-Download überschritten."))
                    block = response.read(65536)
                    if not block:
                        break
                    size += len(block)
                    if size > limit:
                        raise UpdateError(tr("Update-Download ist zu groß."))
                    output.write(block)
                    self.progress(size, total)
        return size

    def verify_manifest(self, raw, signature):
        from cryptography.exceptions import InvalidSignature
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

        if len(raw) > 65536 or len(signature) > 256:
            raise UpdateError(tr("Updatebeschreibung ist zu groß."))
        try:
            key = base64.b64decode(
                (self.bundle / "update-public-key.txt").read_text().strip(), validate=True
            )
            Ed25519PublicKey.from_public_bytes(key).verify(
                base64.b64decode(signature.strip(), validate=True), raw
            )
        except (ValueError, InvalidSignature) as error:
            raise UpdateError(tr("Die Update-Signatur ist ungültig.")) from error
        try:
            data = json.loads(raw)
        except (ValueError, UnicodeError) as error:
            raise UpdateError(tr("Updatebeschreibung ist unlesbar.")) from error
        if (
            not isinstance(data, dict)
            or data.get("product") != "vicious-sid-player"
            or type(data.get("schema")) is not int
            or not self.matches_platform(data)
            or data.get("arch") != "x86_64"
        ):
            raise UpdateError(tr("Das Update gehört nicht zu dieser Anwendung oder Plattform."))
        candidate = data.get("version")
        version(candidate)
        expected = f"https://github.com/{REPOSITORY}/releases/download/v{candidate}/{self.package_name(candidate)}"
        if (
            data.get("url") != expected
            or type(data.get("size")) is not int
            or not 0 < data["size"] <= MAX_PACKAGE
            or not isinstance(data.get("sha256"), str)
            or not re.fullmatch(r"[0-9a-f]{64}", data["sha256"])
            or not isinstance(data.get("notes", ""), str)
            or len(data.get("notes", "")) > 12000
        ):
            raise UpdateError(tr("Ungültige Paketangaben im Update."))
        return data

    def fetch_manifest(self):
        with tempfile.TemporaryDirectory(prefix="vicious-update-check-") as temporary:
            raw, signature = Path(temporary) / "manifest", Path(temporary) / "signature"
            self.download(self.feed, raw, 65536)
            self.download(self.feed + ".sig", signature, 256)
            return self.verify_manifest(raw.read_bytes(), signature.read_bytes())

    def check(self):
        data = self.fetch_manifest()
        current = (self.bundle / "VERSION").read_text().strip()
        return data if version(data["version"]) > version(current) else None

    def download_verified(self, data, archive):
        size = self.download(data["url"], archive, data["size"])
        digest = hashlib.sha256()
        with archive.open("rb") as source:
            for block in iter(lambda: source.read(1048576), b""):
                self.check_cancelled()
                digest.update(block)
        if size != data["size"] or digest.hexdigest() != data["sha256"]:
            raise UpdateError(tr("Das Paket stimmt nicht mit der signierten Prüfsumme überein."))


class LinuxUpdater(SignedUpdater):
    feed = FEED

    def matches_platform(self, data):
        return data.get("schema") == 1 and platform.machine() == "x86_64"

    def package_name(self, candidate):
        return f"vicious-sid-player-{candidate}-linux-x86_64.tar.gz"

    def installation(self):
        root = self.bundle.parent.parent
        current = root / "current"
        if (
            self.bundle.parent.name != "versions"
            or root.name != "vicious-sid-player"
            or root.parent.name != "share"
            or not current.is_symlink()
            or current.resolve() != self.bundle
            or root.stat().st_uid != os.getuid()
        ):
            raise UpdateError(
                tr(
                    "Updates sind nur in der aktiven Benutzerinstallation möglich. Nach einem Update bitte neu starten."
                )
            )
        return root, root.parent.parent

    def install(self, expected):
        import fcntl

        root, prefix = self.installation()
        descriptor = os.open(root / ".update-lock", os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        try:
            try:
                fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError as error:
                raise UpdateError(tr("Eine andere Aktualisierung läuft bereits.")) from error
            self.installation()
            data = self.check()
            if data is None or any(data[key] != expected[key] for key in ("version", "sha256")):
                raise UpdateError(tr("Das Updateangebot hat sich geändert. Bitte erneut prüfen."))
            with tempfile.TemporaryDirectory(prefix=".update-", dir=root) as temporary:
                work = Path(temporary)
                archive = work / "package.tar.gz"
                self.download_verified(data, archive)
                stage = work / "package"
                stage.mkdir()
                self.extract(archive, stage)
                package = stage / "vicious-sid-player-linux"
                if (package / "VERSION").read_text().strip() != data["version"] or (
                    package / "update-public-key.txt"
                ).read_bytes() != (self.bundle / "update-public-key.txt").read_bytes():
                    raise UpdateError(
                        tr("Paketversion oder Updateschlüssel stimmen nicht überein.")
                    )
                self.check_cancelled()
                empty = work / "empty-library"
                empty.mkdir()
                result = subprocess.run(
                    [
                        str(package / "bin/vicious-sid-desktop-engine"),
                        "--support-dir",
                        str(work / "smoke-support"),
                        "--root",
                        str(empty),
                    ],
                    input='{"op":"quit"}\n',
                    text=True,
                    capture_output=True,
                    timeout=20,
                    check=True,
                )
                if not any(
                    json.loads(line).get("event") == "ready" for line in result.stdout.splitlines()
                ):
                    raise UpdateError(tr("Die neue Audio-Engine konnte nicht gestartet werden."))
                self.check_cancelled()
                self.installation()
                # Ausschließlich den bereits installierten, vertrauten Installer
                # aufrufen. Er prüft den Import und rollt Fehler atomar zurück.
                spec = importlib.util.spec_from_file_location(
                    "vicious_update_installer", self.bundle / "install.py"
                )
                installer = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(installer)
                installer.install_with_update_lock(package, prefix)
                return data["version"]
        finally:
            os.close(descriptor)

    def extract(self, archive, destination):
        with tarfile.open(archive, "r:gz") as tar:
            seen, size = set(), 0
            for count, member in enumerate(tar, 1):
                self.check_cancelled()
                path = PurePosixPath(member.name)
                if (
                    count > 20000
                    or path.is_absolute()
                    or ".." in path.parts
                    or not path.parts
                    or path.parts[0] != "vicious-sid-player-linux"
                    or not (member.isfile() or member.isdir())
                    or path in seen
                ):
                    raise UpdateError(tr("Unsicherer Archivpfad oder Dateityp im Update."))
                seen.add(path)
                size += member.size
                if member.size < 0 or member.size > MAX_PACKAGE or size > 1024**3:
                    raise UpdateError(tr("Entpacktes Update ist zu groß."))
                target = destination.joinpath(*path.parts)
                if member.isdir():
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with tar.extractfile(member) as source, target.open("xb") as output:
                        shutil.copyfileobj(source, output, 1048576)
                    target.chmod(0o755 if member.mode & 0o111 else 0o644)


class WindowsUpdater(SignedUpdater):
    feed = "https://danielmuellerir.github.io/vicious-sidplayer/windows/stable.json"

    def matches_platform(self, data):
        return (
            data.get("schema") == 2
            and data.get("platform") == "windows"
            and data.get("channel") == "stable"
            # Maßgeblich ist die Architektur der installierten App. Bei
            # x64-Emulation meldet platform.machine() die ARM64-Hardware.
            and sysconfig.get_platform() == "win-amd64"
        )

    def package_name(self, candidate):
        if any(n > 65535 for n in version(candidate)) or candidate != ".".join(
            map(str, version(candidate))
        ):
            raise UpdateError(tr("Ungültige Update-Version."))
        return f"ViciousSIDPlayer-{candidate}-windows-x64.exe"

    def installation(self):
        root = self.bundle.parent.parent
        name = self.bundle.name
        current = (self.bundle / "VERSION").read_text().strip()
        version(current)
        if (
            self.bundle.parent.name != "versions"
            or not re.fullmatch(re.escape(current) + r"(?:-retry-[1-9]\d{0,3})?", name)
            or not (root / "ViciousSIDPlayerLauncher.exe").is_file()
            or (root / "vicious-install.state").read_bytes()
            != f"vicious-install-v1\n{name}\n\n\n".encode("ascii")
        ):
            raise UpdateError(
                tr(
                    "Updates sind nur in der aktiven Benutzerinstallation möglich. Nach einem Update bitte neu starten."
                )
            )
        return root

    def check(self):
        root = self.installation()
        data = super().check()
        if data and (root / "vicious-failed-version").exists():
            if (root / "vicious-failed-version").read_text().strip() == data["version"]:
                raise UpdateError(tr("Der Start dieser Version ist bereits fehlgeschlagen."))
        return data

    def verify_publisher(self, setup):
        # Windows PowerShell gehört zur Windows-Installation. Pfade und
        # Fingerabdruck werden ausschließlich als Daten übergeben.
        publisher = (self.bundle / "publisher.txt").read_text().strip()
        if not re.fullmatch(r"[a-fA-F0-9]{40}", publisher):
            raise UpdateError(tr("Die Windows-Signatur ist ungültig."))
        script = """
        $ErrorActionPreference = 'Stop'
        $s = Get-AuthenticodeSignature -LiteralPath $env:VICIOUS_SETUP
        $untrusted = [ComponentModel.Win32Exception]::new(0x800B0109).Message.Trim()
        if (!$s.SignerCertificate -or $s.SignerCertificate.Thumbprint -ne $env:VICIOUS_SIGNER -or
            ($s.Status -ne 'Valid' -and
             ($s.Status -ne 'UnknownError' -or $s.StatusMessage.Trim() -ne $untrusted))) { exit 1 }
        """
        shell = Path(os.environ["SystemRoot"]) / "System32/WindowsPowerShell/v1.0/powershell.exe"
        # Vererbte Suchpfade aus PowerShell 7 können Windows PowerShell
        # das falsche Security-Modul laden lassen. Nur Systemmodule zulassen.
        environment = {k: v for k, v in os.environ.items() if k.upper() != "PSMODULEPATH"}
        environment["PSModulePath"] = str(shell.parent / "Modules")
        result = subprocess.run(
            [shell, "-NoProfile", "-NonInteractive", "-Command", script],
            env=dict(environment, VICIOUS_SETUP=str(setup), VICIOUS_SIGNER=publisher),
            creationflags=subprocess.CREATE_NO_WINDOW,
            timeout=60,
        )
        if result.returncode:
            raise UpdateError(tr("Die Windows-Signatur ist ungültig."))

    def install(self, expected):
        import msvcrt

        root = self.installation()
        with (root / "vicious-update.lock").open("a+b") as lock:
            try:
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            except OSError as error:
                raise UpdateError(tr("Eine andere Aktualisierung läuft bereits.")) from error
            data = self.check()
            if data is None or any(data[key] != expected[key] for key in ("version", "sha256")):
                raise UpdateError(tr("Das Updateangebot hat sich geändert. Bitte erneut prüfen."))
            with tempfile.TemporaryDirectory(prefix=".update-", dir=root) as temporary:
                setup = Path(temporary) / "setup.exe"
                self.download_verified(data, setup)
                self.verify_publisher(setup)
                self.installation()
                self.check_cancelled()
                # Ab dem Start schließt Setup die Transaktion selbst ab.
                subprocess.run(
                    [setup, "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", f"/DIR={root}"],
                    cwd=temporary,
                    check=True,
                )
                return data["version"]


Updater = WindowsUpdater if WINDOWS else LinuxUpdater
