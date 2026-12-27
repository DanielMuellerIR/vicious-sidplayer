#!/usr/bin/env python3
"""Windows-Setup mit dem unabhängig geprüften Authenticode-Build abgleichen."""

import argparse
import base64
import hashlib
import json
from pathlib import Path
import re

parser = argparse.ArgumentParser()
parser.add_argument("setup", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--sha256", required=True)
parser.add_argument("--notes", type=Path)
parser.add_argument("--verify", action="store_true")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
version = (root / "VERSION").read_text().strip()
name = f"ViciousSIDPlayer-{version}-windows-x64.exe"
if (
    not re.fullmatch(r"(?:0|[1-9][0-9]{0,4})(?:\.(?:0|[1-9][0-9]{0,4})){2}", version)
    or max(map(int, version.split("."))) > 65535
    or args.setup.name != name
    or not 0 < args.setup.stat().st_size <= 512 * 1024**2
):
    raise ValueError("Versionsnummer, Dateiname oder Paketgröße ungültig.")
digest = hashlib.sha256()
with args.setup.open("rb") as source:
    for block in iter(lambda: source.read(1048576), b""):
        digest.update(block)
if digest.hexdigest() != args.sha256.lower():
    raise ValueError("Das Windows-Paket weicht vom geprüften Setup ab.")
manifest = dict(
    schema=2,
    product="vicious-sid-player",
    platform="windows",
    arch="x86_64",
    channel="stable",
    version=version,
    url=f"https://github.com/DanielMuellerIR/vicious-sidplayer/releases/download/v{version}/{name}",
    size=args.setup.stat().st_size,
    sha256=digest.hexdigest(),
    notes=args.notes.read_text(encoding="utf-8")[:12000] if args.notes else "",
)
raw = (json.dumps(manifest, ensure_ascii=False, sort_keys=True) + "\n").encode()
if len(raw) > 65536:
    raise ValueError("Versionshinweise sind zu lang.")
if args.verify:
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

    key = (root / "config/sparkle-public-key.txt").read_bytes()
    signature = args.output.with_suffix(".json.sig").read_bytes()
    if args.output.read_bytes() != raw:
        raise ValueError("Das signierte Manifest stimmt nicht mit dem Setup überein.")
    Ed25519PublicKey.from_public_bytes(base64.b64decode(key.strip(), validate=True)).verify(
        base64.b64decode(signature.strip(), validate=True), raw
    )
else:
    args.output.parent.mkdir(exist_ok=True, parents=True)
    args.output.write_bytes(raw)
