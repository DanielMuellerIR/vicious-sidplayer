"""Den echten Manifestgenerator, den Client und die Kanalübernahme offline prüfen."""

import argparse
import base64
import hashlib
import io
from pathlib import Path
import runpy
import sys
import tempfile
from unittest.mock import patch

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "desktop"))
from vicious_sid.update import WindowsUpdater  # noqa: E402


def script(name, *args):
    path = ROOT / "scripts" / name
    with patch.object(sys, "argv", [str(path), *map(str, args)]):
        runpy.run_path(str(path), run_name="__main__")


def run(folder, setup):
    version = (ROOT / "VERSION").read_text().strip()
    if not setup:
        setup = folder / f"ViciousSIDPlayer-{version}-windows-x64.exe"
        setup.write_bytes(b"fixture")
    with setup.open("rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    manifest = folder / "stable.json"
    generate = (
        "windows-update-manifest.py",
        setup,
        manifest,
        "--sha256",
        digest.upper(),
        "--notes",
        ROOT / "RELEASE_NOTES.md",
    )
    script(*generate)
    raw = manifest.read_bytes()
    key = Ed25519PrivateKey.generate()
    signature = base64.b64encode(key.sign(raw)) + b"\n"
    public = base64.b64encode(key.public_key().public_bytes_raw())
    manifest.with_suffix(".json.sig").write_bytes(signature)
    (folder / "update-public-key.txt").write_bytes(public)
    updater = WindowsUpdater(folder)
    offer = updater.verify_manifest(raw, signature)
    assert offer["version"] == version and offer["sha256"] == digest
    read = Path.read_bytes

    def test_key(path):
        return public if path == ROOT / "config/sparkle-public-key.txt" else read(path)

    def serve(url, timeout):
        assert timeout and url in (updater.feed, updater.feed + ".sig")
        response = io.BytesIO(signature if url.endswith(".sig") else raw)
        response.status, response.url = 200, url
        return response

    with patch.object(Path, "read_bytes", test_key), patch("urllib.request.urlopen", serve):
        script(*generate, "--verify")
        script("preserve-update-channel.py", "windows", folder)
        assert (folder / "windows/stable.json").read_bytes() == raw
        assert (folder / "windows/stable.json.sig").read_bytes() == signature
        manifest.write_bytes(raw + b" ")
        try:
            script(*generate, "--verify")
        except ValueError:
            pass
        else:
            raise AssertionError("Abweichendes Manifest akzeptiert")
    print("OK Manifest, Ed25519-Testschlüssel, Übernahme und Manipulationsschutz", version)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--setup", type=Path)
    with tempfile.TemporaryDirectory() as work:
        run(Path(work), parser.parse_args().setup)
