"""Vertrauensgrenzen des Windows-Updaters, offline mit flüchtigem Testschlüssel."""

import base64
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "desktop"))
from vicious_sid.update import REPOSITORY, WindowsUpdater, UpdateError, require_https  # noqa: E402


class WindowsUpdateTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        bundle = self.root / "versions/1.2.3-retry-1"
        bundle.mkdir(parents=True)
        (bundle / "VERSION").write_text("1.2.3")
        (self.root / "ViciousSIDPlayerLauncher.exe").touch()
        self.state = self.root / "vicious-install.state"
        self.state.write_bytes(b"vicious-install-v1\n1.2.3-retry-1\n\n\n")
        self.key = Ed25519PrivateKey.generate()
        (bundle / "update-public-key.txt").write_bytes(
            base64.b64encode(self.key.public_key().public_bytes_raw())
        )
        self.updater = WindowsUpdater(bundle)
        self.data = dict(
            schema=2,
            product="vicious-sid-player",
            platform="windows",
            arch="x86_64",
            channel="stable",
            version="1.2.4",
            size=4,
            sha256=hashlib.sha256(b"test").hexdigest(),
            url=f"https://github.com/{REPOSITORY}/releases/download/v1.2.4/ViciousSIDPlayer-1.2.4-windows-x64.exe",
        )
        machine = patch("vicious_sid.update.sysconfig.get_platform", return_value="win-amd64")
        machine.start()
        self.addCleanup(machine.stop)

    def verify(self, **changes):
        raw = json.dumps(self.data | changes).encode()
        return self.updater.verify_manifest(raw, base64.b64encode(self.key.sign(raw)))

    def test_signature_and_strict_platform(self):
        with patch("vicious_sid.update.platform.machine", return_value="ARM64"):
            self.assertEqual(self.data, self.verify())
        raw = json.dumps(self.data).encode()
        with self.assertRaises(UpdateError):
            self.updater.verify_manifest(raw + b" ", base64.b64encode(self.key.sign(raw)))
        for key, value in (
            ("schema", 1),
            ("schema", True),
            ("platform", "linux"),
            ("arch", "arm64"),
            ("product", "other"),
            ("channel", "beta"),
            ("version", "1.02.4"),
            ("sha256", "abcd"),
            ("size", -1),
            ("size", True),
            ("size", 2**31),
            ("notes", "x" * 12001),
            ("url", self.data["url"] + "?other"),
        ):
            with self.subTest(key=key), self.assertRaises(UpdateError):
                self.verify(**{key: value})
        with (
            patch("vicious_sid.update.sysconfig.get_platform", return_value="win-arm64"),
            self.assertRaises(UpdateError),
        ):
            self.verify()

    def test_stale_pending_failed_and_offline(self):
        with patch.object(self.updater, "fetch_manifest", return_value=self.data) as fetch:
            self.assertEqual(self.updater.check(), self.data)
            for stale in ("1.2.3", "1.2.2"):
                fetch.return_value = self.data | {"version": stale}
                self.assertIsNone(self.updater.check())
            fetch.return_value = self.data
            (self.root / "vicious-failed-version").write_text("1.2.4")
            with self.assertRaises(UpdateError):
                self.updater.check()
            fetch.side_effect = OSError("offline")
            with self.assertRaises(OSError):
                self.updater.check()
            self.state.write_bytes(b"vicious-install-v1\n1.2.3-retry-1\n1.2.4\n\n")
            with self.assertRaises(UpdateError):
                self.updater.check()

    def test_invalid_download_and_cancel(self):
        for url in ("http://github.com/", "https://github.com:444/", "https://github.com.invalid/"):
            with self.assertRaises(UpdateError):
                require_https(url)
        path = self.root / "setup.exe"
        path.write_bytes(b"fake")
        with patch.object(self.updater, "download", return_value=4), self.assertRaises(UpdateError):
            self.updater.download_verified(self.data, path)
        path.write_bytes(b"test")
        self.updater.cancel = lambda: True
        with patch.object(self.updater, "download", return_value=4), self.assertRaises(UpdateError):
            self.updater.download_verified(self.data, path)


if __name__ == "__main__":
    unittest.main()
