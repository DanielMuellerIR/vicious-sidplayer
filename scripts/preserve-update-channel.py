#!/usr/bin/env python3
"""Bei Teil-Releases nur bereits signierte, unveränderte Kanäle übernehmen."""

import argparse
import base64
from pathlib import Path
import re
from urllib.error import HTTPError
from urllib.request import urlopen

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

parser = argparse.ArgumentParser()
parser.add_argument("channel", choices=("macos", "linux", "windows"))
parser.add_argument("destination", type=Path)
parser.add_argument("--allow-unpublished", action="store_true")
args = parser.parse_args()
key = (Path(__file__).resolve().parents[1] / "config/sparkle-public-key.txt").read_bytes()
public = Ed25519PublicKey.from_public_bytes(base64.b64decode(key.strip(), validate=True))


def fetch(name, limit):
    url = f"https://danielmuellerir.github.io/vicious-sidplayer/{name}"
    with urlopen(url, timeout=30) as reply:
        data = reply.read(limit + 1)
        if len(data) > limit or reply.url != url or reply.status != 200:
            raise ValueError("Unzulässige Antwort für den bisherigen Updatekanal.")
        return data


if args.channel == "macos":
    raw = fetch("appcast.xml", 4 * 1024**2)
    marker = re.search(
        rb"<!-- sparkle-signatures:\nedSignature: (\S+)\nlength: (\d+)\n-->\s*\Z", raw
    )
    if not marker or marker.start() != int(marker[2]):
        raise ValueError("Signatur des bisherigen Appcasts fehlt.")
    public.verify(base64.b64decode(marker[1], validate=True), raw[: marker.start()])
    (args.destination / "appcast.xml").write_bytes(raw)
else:
    import json

    name = f"{args.channel}/stable.json"
    try:
        raw = fetch(name, 65536)
    except HTTPError as error:
        # Bis zur ersten Windows-Veröffentlichung existiert dieser Kanal nicht.
        # Eine fehlende Signatur oder ein sonstiger Abruffehler bleibt fatal.
        if args.channel == "windows" and args.allow_unpublished and error.code == 404:
            print("Kein bestehender Windows-Kanal.")
            raise SystemExit(0) from None
        raise
    signature = fetch(name + ".sig", 256)
    public.verify(base64.b64decode(signature.strip(), validate=True), raw)
    data = json.loads(raw)
    if (
        data["product"] != "vicious-sid-player"
        or data["arch"] != "x86_64"
        or data["schema"] != (2 if args.channel == "windows" else 1)
        or data.get("platform", "linux") != args.channel
        or data.get("channel", "stable") != "stable"
        or f"-{args.channel}-" not in data["url"]
    ):
        raise ValueError("Falscher Updatekanal.")
    target = args.destination / name
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(raw)
    target.with_suffix(".json.sig").write_bytes(signature)
