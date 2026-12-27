#!/usr/bin/env python3
"""Je Plattform gewinnt die höchste stabile Version mit passendem Paket."""

import json
import re
import sys

tag = sys.argv[1]
latest = {}
for row in sys.stdin:
    release, assets = json.loads(row)
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", release):
        continue
    version = release[1:]
    number = tuple(map(int, version.split(".")))
    available = {
        "macos": any(name.endswith(".dmg") for name in assets),
        "linux": f"vicious-sid-player-{version}-linux-x86_64.tar.gz" in assets,
        "windows": f"ViciousSIDPlayer-{version}-windows-x64.exe" in assets,
    }
    for platform, found in available.items():
        if found and (platform not in latest or number > latest[platform][0]):
            latest[platform] = (number, release)

channels = sorted(name for name, (_, release) in latest.items() if release == tag)
if not channels:
    sys.exit("No current stable update package in this release.")
for channel in channels:
    print(channel)
