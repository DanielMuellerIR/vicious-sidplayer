"""Den Paketinhalt und lokale Pfade vor dem Signieren prüfen."""

import argparse
from pathlib import Path


def check(bundle, launcher):
    root = Path(__file__).resolve().parents[2]
    exclusions = {
        ".sid",
        ".wav",
        ".mp3",
        ".flac",
        ".m4a",
        ".pdb",
        ".obj",
        ".lib",
        ".pyc",
        ".pfx",
        ".p12",
        ".key",
        ".dmg",
        ".tmp",
        ".mdmp",
    }
    for path in bundle.rglob("*"):
        if path.is_symlink() or path.is_junction() or path.suffix.lower() in exclusions:
            raise ValueError(f"Unzulässiger Paketinhalt: {path.name}")
    paths = [root, Path.home(), launcher.parent, bundle]
    for program in [
        launcher,
        bundle / "ViciousSIDPlayer.exe",
        bundle / "bin/vicious-sid-desktop-engine.exe",
        bundle / "bin/vicious-sid.exe",
        bundle / "bin/sidcheck.exe",
    ]:
        data = program.read_bytes().lower()
        if not data.startswith(b"mz"):
            raise ValueError(f"Kein Windows-Programm: {program.name}")
        for path in paths:
            for name in (str(path), path.as_posix()):
                if any(name.lower().encode(codec) in data for codec in ("utf-8", "utf-16le")):
                    raise ValueError(f"Lokaler Pfad in {program.name}")
    print("Paketinhalt und Programme OK")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    parser.add_argument("launcher", type=Path)
    args = parser.parse_args()
    check(args.bundle.resolve(), args.launcher.resolve())
