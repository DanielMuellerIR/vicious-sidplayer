#!/usr/bin/env python3
"""Erstellt und prüft das Quellarchiv passend zum Windows-Setup."""

import argparse
import hashlib
import json
import re
import shutil
import ssl
import tarfile
from email.parser import BytesParser
from pathlib import Path, PurePosixPath
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
WINDOWS = ROOT / "windows"
FONTS = Path("desktop/vicious_sid/assets/fonts")
PYPI = ("cryptography", "cffi", "pycparser")
QT = ("qtbase", "qtsvg", "qttranslations")
SHA256 = re.compile(r"[0-9a-f]{64}")
VERSION = re.compile(r"\d+\.\d+\.\d+", re.ASCII)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def checked(path, expected=None):
    if not path.is_file() or path.is_symlink() or not path.stat().st_size:
        raise ValueError(f"Datei fehlt oder ist leer: {path.name}")
    if expected is not None and (not SHA256.fullmatch(expected) or digest(path) != expected):
        raise ValueError(f"SHA-256 stimmt nicht: {path.name}")
    return path


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Doppeltes JSON-Feld: {key}")
        result[key] = value
    return result


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"), object_pairs_hook=unique_keys)


def python_pins(root=ROOT):
    binary = read_json(root / "windows/python.json")
    embed = []
    wheels = {}
    for row in binary:
        name = row["file"]
        if match := re.fullmatch(r"python-(\d+\.\d+\.\d+)-embed-amd64\.zip", name):
            embed.append(match[1])
        elif match := re.fullmatch(r"([a-z0-9_]+)-(\d+\.\d+(?:\.\d+)?)-[a-zA-Z0-9_.-]+\.whl", name):
            if match[1] in wheels:
                raise ValueError(f"Doppeltes Wheel: {match[1]}")
            wheels[match[1]] = match[2]
        else:
            raise ValueError(f"Unerwartetes Python-Paket: {name}")
    if (
        len(embed) != 1
        or set(wheels) != {*PYPI, "pyside6_essentials", "shiboken6"}
        or wheels["pyside6_essentials"] != wheels["shiboken6"]
    ):
        raise ValueError("Python-Paketliste und Quellarchiv passen nicht zusammen.")
    return embed[0], wheels


def source_plan(python, wheels, openssl):
    """Dateinamen und öffentliche Bezugsorte an die verwendeten Versionen binden."""
    plan = {}
    filename = f"Python-{python}.tar.xz"
    plan["cpython"] = (
        python,
        [(filename, f"https://www.python.org/ftp/python/{python}/{filename}")],
    )
    qt = wheels["pyside6_essentials"]
    branch = qt.rsplit(".", 1)[0]
    for module in QT:
        filename = f"{module}-everywhere-src-{qt}.tar.xz"
        plan[module] = (
            qt,
            [(filename, f"https://download.qt.io/archive/qt/{branch}/{qt}/submodules/{filename}")],
        )
    filename = f"pyside-setup-everywhere-src-{qt}.tar.xz"
    snapshot = f"pyside-setup-v{qt}.tar.gz"
    plan["pyside-setup"] = (
        qt,
        [
            (
                filename,
                f"https://download.qt.io/official_releases/QtForPython/pyside6/PySide6-{qt}-src/{filename}",
            ),
            (snapshot, f"https://code.qt.io/cgit/pyside/pyside-setup.git/snapshot/{snapshot}"),
        ],
    )
    for name in PYPI:
        version = wheels[name]
        filename = f"{name}-{version}.tar.gz"
        # PyPI ordnet jedem veröffentlichten Source-Archiv einen eigenen URL-Pfad zu.
        plan[name] = (version, [(filename, None)])
    for version in set(openssl.values()):
        filename = f"openssl-{version}.tar.gz"
        plan[f"openssl-{version}"] = (
            version,
            [
                (
                    filename,
                    f"https://github.com/openssl/openssl/releases/download/openssl-{version}/{filename}",
                ),
            ],
        )
    return plan


def openssl_versions():
    from cryptography.hazmat.backends.openssl.backend import backend

    versions = {"cpython": ssl.OPENSSL_VERSION, "cryptography": backend.openssl_version_text()}
    normalized = {}
    for component, version in versions.items():
        match = re.fullmatch(r"OpenSSL (\d+\.\d+\.\d+)(?:\s.*)?", version)
        if not match:
            raise ValueError(f"OpenSSL-Quellversion konnte nicht bestimmt werden: {component}")
        normalized[component] = match[1]
    return normalized


def matches_source(filename, url, candidates):
    return any(
        filename == name
        and (
            url == fixed_url
            if fixed_url
            else re.fullmatch(
                r"https://files\.pythonhosted\.org/packages/[a-f0-9]{2}/[a-f0-9]{2}/[a-f0-9]{60}/"
                + re.escape(name),
                url,
            )
        )
        for name, fixed_url in candidates
    )


def locked_sources(cache, lock, expected):
    if set(lock) != set(expected):
        missing = sorted(set(expected) - set(lock))
        extra = sorted(set(lock) - set(expected))
        raise ValueError(
            f"Unpassende Quellliste. Fehlend: {', '.join(missing)}. Zusätzlich: {', '.join(extra)}."
        )
    entries = {}
    sources = {}
    for component, (version, candidates) in expected.items():
        row = lock[component]
        if (
            not isinstance(row, dict)
            or set(row) != {"file", "version", "url", "sha256"}
            or not all(isinstance(value, str) for value in row.values())
            or row["version"] != version
            or not matches_source(row["file"], row["url"], candidates)
        ):
            raise ValueError(f"Version, Dateiname oder Bezugsquelle passt nicht: {component}")
        path = checked(cache / row["file"], row["sha256"])
        root = path.name.removesuffix(".tar.gz").removesuffix(".tar.xz")
        with tarfile.open(path, "r:*") as archive:
            if not any(
                member.isfile() and member.size and PurePosixPath(member.name).parts[:1] == (root,)
                for member in archive
            ):
                raise ValueError(f"Erwarteter Quellordner fehlt: {path.name}")
        member = f"upstream/{row['file']}"
        entries[member] = path
        sources[component] = {
            "version": version,
            "url": row["url"],
            "sha256": row["sha256"],
            "archive": member,
        }
    return entries, sources


def license_sources(root):
    windows = root / "windows"
    sources = {
        f"licenses/{path.name}": path
        for path in (root / "linux/licenses").glob("*.txt")
        if path.name != "Swift-LICENSE.txt"
    }
    for name in (
        "Swift-LICENSE.txt",
        "installer/LICENSE-MIT.txt",
        "installer/VC-Runtime-de.txt",
        "installer/VC-Runtime-en.txt",
        "THIRD_PARTY.md",
    ):
        path = windows / name
        sources[f"licenses/{path.name}"] = path
    sources["licenses/fonts/OFL.txt"] = root / FONTS / "OFL.txt"
    return sources


def project_sources(root):
    entries = {
        name: root / name
        for name in (
            "Package.swift",
            "Package.resolved",
            "VERSION",
            "LICENSE",
            "windows/python.json",
            "windows/audio.json",
            "windows/audio-sources.json",
            "windows/build.ps1",
            "windows/native.ps1",
            "windows/stage.ps1",
            "windows/python.ps1",
            "windows/release.ps1",
            "windows/installer/build-audio.sh",
            "windows/installer/ViciousSIDPlayer.iss",
        )
    }
    entries["README.md"] = root / "windows/SOURCES.md"
    entries["fonts/SOURCE.json"] = root / FONTS / "SOURCE.json"
    return entries


def bundle_licenses(bundle, wheels, ffmpeg):
    entries = {
        name: checked(bundle / name, digest(original))
        for name, original in license_sources(ROOT).items()
        if name != "licenses/fonts/OFL.txt"
    }
    for name, expected in read_json(WINDOWS / "audio.json").items():
        if name.startswith("bin/"):
            checked(bundle / name, expected)
        else:
            path = checked(bundle / "licenses/audio" / name, expected)
            entries[f"licenses/audio/{name}"] = path
    with tarfile.open(ffmpeg, "r:gz") as archive:
        notice = archive.extractfile(f"{ffmpeg.name.removesuffix('.tar.gz')}/COPYING.LGPLv2.1")
        if notice is None:
            raise ValueError("FFmpeg-Quellarchiv enthält keinen Lizenztext.")
        with notice:
            if hashlib.file_digest(notice, "sha256").hexdigest() != digest(
                entries["licenses/audio/LICENSE.txt"]
            ):
                raise ValueError("FFmpeg-Lizenz stimmt nicht mit den Quelltexten überein.")

    python = bundle / "python"
    entries["licenses/cpython/LICENSE.txt"] = checked(python / "LICENSE.txt")
    for name, version in wheels.items():
        folder = python / f"{name}-{version}.dist-info"
        metadata = BytesParser().parsebytes(
            checked(folder / "METADATA").read_bytes(), headersonly=True
        )
        project = re.sub(r"[-_.]+", "_", metadata.get("Name", "").lower())
        if project != name or metadata.get("Version") != version:
            raise ValueError(f"Wheel-Name oder -Version stimmt nicht: {name}")
        notices = [
            path
            for path in folder.rglob("*")
            if path.is_file()
            and (
                "licenses" in {part.lower() for part in path.relative_to(folder).parts[:-1]}
                or path.name.upper().startswith(("LICENSE", "COPYING", "NOTICE"))
            )
        ]
        if not notices:
            raise ValueError(f"Lizenztexte im Wheel fehlen: {name}")
        for path in notices:
            entries[f"licenses/{name}/{path.relative_to(folder).as_posix()}"] = checked(path)

    fonts = bundle / "app/vicious_sid/assets/fonts"
    provenance = read_json(ROOT / FONTS / "SOURCE.json")
    for name, values in provenance["files"].items():
        checked(fonts / name, values["sha256"])
    entries["licenses/fonts/OFL.txt"] = checked(fonts / "OFL.txt", digest(ROOT / FONTS / "OFL.txt"))
    return entries


def source_inputs(bundle, cache, lock, openssl):
    python, wheels = python_pins()
    entries, sources = locked_sources(cache, lock, source_plan(python, wheels, openssl))
    audio = read_json(WINDOWS / "audio-sources.json")
    ffmpeg = checked(cache / audio["ffmpeg"]["file"], audio["ffmpeg"]["sha256"])
    ffmpeg_member = f"upstream/{ffmpeg.name}"
    entries[ffmpeg_member] = ffmpeg
    sources["ffmpeg"] = {**audio["ffmpeg"], "archive": ffmpeg_member}
    entries.update(bundle_licenses(bundle, wheels, ffmpeg))
    entries.update({name: checked(path) for name, path in project_sources(ROOT).items()})
    # Das Inventar macht auch die vom Toolchain- und Wheel-Anbieter
    # mitgelieferten binären Laufzeitdateien im konkreten Setup sichtbar.
    binaries = {
        path.relative_to(bundle).as_posix(): digest(checked(path))
        for directory in ("bin", "python")
        for path in (bundle / directory).rglob("*")
        if path.suffix.lower() in {".dll", ".pyd"}
    }
    return entries, {
        "sources": sources,
        "ffmpeg_toolchain": audio["toolchain"],
        "openssl": openssl,
        "python_wheels": wheels,
        "runtime_files": binaries,
    }


def archive_name(version):
    return f"ViciousSIDPlayer-{version}-windows-x64-sources.zip"


def versioned_setup(version):
    return f"ViciousSIDPlayer-{version}-windows-x64.exe"


def pack(bundle, cache, lock, setup, output, openssl):
    version = (ROOT / "VERSION").read_text(encoding="ascii").strip()
    if (
        not VERSION.fullmatch(version)
        or setup.name != versioned_setup(version)
        or (bundle / "VERSION").read_text(encoding="ascii").strip() != version
    ):
        raise ValueError("Setup und Bundle müssen zur Projektversion gehören.")
    entries, report = source_inputs(bundle, cache, read_json(lock), openssl)
    report.update(
        {
            "schema": 1,
            "version": version,
            "arch": "x64",
            "project_source": f"https://github.com/DanielMuellerIR/vicious-sidplayer/tree/v{version}",
            "setup": {"file": setup.name, "sha256": digest(checked(setup))},
            "files": {name: digest(path) for name, path in entries.items()},
        }
    )
    path = output / archive_name(version)
    with ZipFile(path, "x", compression=ZIP_DEFLATED, compresslevel=6) as archive:
        for name, source in sorted(entries.items()):
            info = ZipInfo(name)
            info.file_size = source.stat().st_size
            info.compress_type = ZIP_DEFLATED
            with source.open("rb") as stream, archive.open(info, "w") as member:
                shutil.copyfileobj(stream, member)
        archive.writestr(
            "source-manifest.json", json.dumps(report, indent=2, sort_keys=True) + "\n"
        )
    with path.with_suffix(".zip.sha256").open("x", encoding="ascii", newline="\n") as checksum:
        checksum.write(f"{digest(path)}  {path.name}\n")


def archive_member(name):
    path = PurePosixPath(name)
    return (
        bool(path.parts)
        and path.as_posix() == name
        and not (path.is_absolute() or "\\" in name or ":" in name or ".." in path.parts)
    )


def runtime_required(python):
    abi = "".join(python.split(".")[:2])
    return {
        "bin/swiftCore.dll",
        "bin/dispatch.dll",
        "bin/vcruntime140.dll",
        "python/python3.dll",
        f"python/python{abi}.dll",
        "python/PySide6/Qt6Core.dll",
        "python/PySide6/QtCore.pyd",
    }


def verify_contents(report, root):
    files = report["files"]
    python, wheels = python_pins(root)
    audio = read_json(root / "windows/audio-sources.json")
    openssl = report.get("openssl")
    if (
        report.get("python_wheels") != wheels
        or report.get("ffmpeg_toolchain") != audio["toolchain"]
        or not isinstance(openssl, dict)
        or set(openssl) != {"cpython", "cryptography"}
        or not all(
            isinstance(value, str) and VERSION.fullmatch(value) for value in openssl.values()
        )
    ):
        raise ValueError("Versionsangaben für Windows-Abhängigkeiten fehlen oder stimmen nicht.")

    planned = source_plan(python, wheels, openssl)
    sources = report.get("sources")
    if not isinstance(sources, dict) or set(sources) != {*planned, "ffmpeg"}:
        raise ValueError("Pflichtquellen im Windows-Quellarchiv fehlen oder stimmen nicht.")
    for component, (version, candidates) in planned.items():
        row = sources[component]
        if (
            not isinstance(row, dict)
            or set(row) != {"version", "url", "sha256", "archive"}
            or not all(isinstance(value, str) for value in row.values())
            or row["version"] != version
            or files.get(row["archive"]) != row["sha256"]
            or not row["archive"].startswith("upstream/")
            or not matches_source(row["archive"].removeprefix("upstream/"), row["url"], candidates)
        ):
            raise ValueError(f"Unpassender Quelleintrag: {component}")
    ffmpeg = audio["ffmpeg"]
    member = f"upstream/{ffmpeg['file']}"
    if sources["ffmpeg"] != {**ffmpeg, "archive": member} or files.get(member) != ffmpeg["sha256"]:
        raise ValueError("FFmpeg-Quelle stimmt nicht mit dem Release-Tag überein.")

    expected = {
        name: digest(path) for name, path in (project_sources(root) | license_sources(root)).items()
    }
    expected.update(
        {
            f"licenses/audio/{name}": sha256
            for name, sha256 in read_json(root / "windows/audio.json").items()
            if not name.startswith("bin/")
        }
    )
    if any(files.get(name) != sha256 for name, sha256 in expected.items()):
        raise ValueError(
            "Projektdateien oder Lizenztexte fehlen oder stimmen nicht mit dem Release-Tag überein."
        )
    if "licenses/cpython/LICENSE.txt" not in files or any(
        not any(name.startswith(f"licenses/{wheel}/") for name in files) for wheel in wheels
    ):
        raise ValueError("Lizenztexte für CPython oder Python-Wheels fehlen.")

    runtime_files = report.get("runtime_files")
    if (
        not isinstance(runtime_files, dict)
        or not runtime_required(python).issubset(runtime_files)
        or not all(
            archive_member(name)
            and name.startswith(("python/", "bin/"))
            and PurePosixPath(name).suffix.lower() in {".dll", ".pyd"}
            and isinstance(sha256, str)
            and SHA256.fullmatch(sha256)
            for name, sha256 in runtime_files.items()
        )
    ):
        raise ValueError("Ungültiges oder unvollständiges Inventar der Windows-Laufzeitdateien.")


def verify(directory, version, root=ROOT):
    if (
        not VERSION.fullmatch(version)
        or (root / "VERSION").read_text(encoding="ascii").strip() != version
    ):
        raise ValueError("Ungültige Projektversion.")
    path = directory / archive_name(version)
    checksum = path.with_suffix(".zip.sha256").read_text(encoding="ascii").splitlines()
    if checksum != [f"{digest(path)}  {path.name}"]:
        raise ValueError("Falsche Prüfsumme für das Windows-Quellarchiv.")
    setup = directory / versioned_setup(version)
    with ZipFile(path) as archive:
        entries = archive.namelist()
        if len(entries) != len({name.casefold() for name in entries}):
            raise ValueError("Doppelte Einträge im Quellarchiv.")
        if "source-manifest.json" not in entries:
            raise ValueError("Quellmetadaten fehlen.")
        member = archive.getinfo("source-manifest.json")
        if not 0 < member.file_size <= 1024 * 1024:
            raise ValueError("Ungültige Quellmetadaten.")
        report = json.loads(archive.read(member), object_pairs_hook=unique_keys)
        if (
            not isinstance(report, dict)
            or report.get("schema") != 1
            or report.get("version") != version
            or report.get("arch") != "x64"
            or report.get("project_source")
            != f"https://github.com/DanielMuellerIR/vicious-sidplayer/tree/v{version}"
            or report.get("setup") != {"file": setup.name, "sha256": digest(checked(setup))}
            or not isinstance(report.get("files"), dict)
            or set(report["files"]) != set(entries) - {member.filename}
        ):
            raise ValueError("Quellarchiv passt nicht zum Windows-Setup.")
        for name, expected in report["files"].items():
            if (
                not archive_member(name)
                or not isinstance(expected, str)
                or not SHA256.fullmatch(expected)
                or archive.getinfo(name).file_size == 0
            ):
                raise ValueError("Ungültiger Dateieintrag im Quellarchiv.")
            with archive.open(name) as stream:
                if hashlib.file_digest(stream, "sha256").hexdigest() != expected:
                    raise ValueError(f"Dateiprüfsumme im Quellarchiv stimmt nicht: {name}")
        verify_contents(report, root)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    build = commands.add_parser("pack")
    for name in ("bundle", "source-cache", "source-lock", "setup", "output"):
        build.add_argument(f"--{name}", type=Path, required=True)
    commands.add_parser("plan", help="Benötigte Quellversionen mit dem Paket-Python anzeigen")
    check = commands.add_parser("verify")
    check.add_argument("directory", type=Path)
    check.add_argument("version")
    check.add_argument("--source-root", type=Path, default=ROOT)
    args = parser.parse_args()
    if args.action == "pack":
        pack(
            args.bundle,
            args.source_cache,
            args.source_lock,
            args.setup,
            args.output,
            openssl_versions(),
        )
    elif args.action == "plan":
        python, wheels = python_pins()
        print(json.dumps(source_plan(python, wheels, openssl_versions()), indent=2, sort_keys=True))
    else:
        verify(args.directory, args.version, args.source_root)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, tarfile.TarError) as error:
        raise SystemExit(str(error)) from error
