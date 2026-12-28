"""Quellen, Lizenztexte und Zuordnung zum Setup mit lokalen Testdateien prüfen."""

import importlib.util
import hashlib
import io
import json
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

TOOL = Path(__file__).resolve().parents[1] / "source-bundle.py"
SPEC = importlib.util.spec_from_file_location("source_bundle", TOOL)
BUNDLE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(BUNDLE)


class SourceArchiveTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.work = Path(work.name)
        self.bundle = self.work / "bundle"
        self.cache = self.work / "cache"
        self.output = self.work / "output"
        for folder in (self.bundle, self.cache, self.output):
            folder.mkdir()
        self.version = (BUNDLE.ROOT / "VERSION").read_text(encoding="ascii").strip()
        self.write(self.bundle / "VERSION", self.version.encode())
        setup_name = BUNDLE.versioned_setup(self.version)
        self.setup = self.output / setup_name
        self.write(self.setup, b"simulated setup")

        python, wheels = BUNDLE.python_pins()
        for name in BUNDLE.runtime_required(python):
            self.write(self.bundle / name, b"simulated library")
        self.openssl = {"cpython": "3.1.1", "cryptography": "3.2.1"}
        self.plan = BUNDLE.source_plan(python, wheels, self.openssl)
        self.lock = {}
        for component, (version, candidates) in self.plan.items():
            filename, url = candidates[0]
            if url is None:
                url = f"https://files.pythonhosted.org/packages/aa/bb/{'c' * 60}/{filename}"
            archive = self.cache / filename
            package = filename.removesuffix(".tar.gz").removesuffix(".tar.xz")
            self.write_tar(archive, {f"{package}/README": f"test source: {component}".encode()})
            self.lock[component] = {
                "version": version,
                "file": filename,
                "url": url,
                "sha256": BUNDLE.digest(archive),
            }
        self.lock_path = self.work / "sources.json"
        self.write(self.lock_path, json.dumps(self.lock).encode())

        audio = BUNDLE.read_json(BUNDLE.WINDOWS / "audio-sources.json")
        ffmpeg = self.cache / audio["ffmpeg"]["file"]
        ffmpeg_license = b"example LGPL license"
        self.write_tar(
            ffmpeg, {f"{ffmpeg.name.removesuffix('.tar.gz')}/COPYING.LGPLv2.1": ffmpeg_license}
        )
        audio["ffmpeg"]["sha256"] = BUNDLE.digest(ffmpeg)
        self.audio_files = {
            "LICENSE.txt": ffmpeg_license,
            "LLVM-MinGW.txt": b"compiler license",
            "bin/ffmpeg.exe": b"simulated ffmpeg",
            "bin/ffprobe.exe": b"simulated ffprobe",
        }
        audio_digests = {}
        for name, contents in self.audio_files.items():
            path = (
                self.bundle / name
                if name.startswith("bin/")
                else self.bundle / "licenses/audio" / name
            )
            self.write(path, contents)
            audio_digests[name] = BUNDLE.digest(path)
        fonts = {}
        provenance = BUNDLE.read_json(BUNDLE.ROOT / BUNDLE.FONTS / "SOURCE.json")
        for name in provenance["files"]:
            path = self.bundle / "app/vicious_sid/assets/fonts" / name
            self.write(path, name.encode())
            fonts[name] = {"sha256": BUNDLE.digest(path)}
        altered = {
            "audio.json": audio_digests,
            "audio-sources.json": audio,
            "SOURCE.json": {**provenance, "files": fonts},
        }
        original_read = BUNDLE.read_json

        def virtual_read(path):
            return altered[path.name] if path.name in altered else original_read(path)

        reader = patch.object(BUNDLE, "read_json", side_effect=virtual_read)
        reader.start()
        self.addCleanup(reader.stop)

        for name in (
            "Swift-LICENSE.txt",
            "installer/LICENSE-MIT.txt",
            "installer/VC-Runtime-de.txt",
            "installer/VC-Runtime-en.txt",
            "THIRD_PARTY.md",
        ):
            path = BUNDLE.WINDOWS / name
            self.write(self.bundle / "licenses" / path.name, path.read_bytes())
        for path in (BUNDLE.ROOT / "linux/licenses").glob("*.txt"):
            if path.name != "Swift-LICENSE.txt":
                self.write(self.bundle / "licenses" / path.name, path.read_bytes())
        self.write(
            self.bundle / "app/vicious_sid/assets/fonts/OFL.txt",
            (BUNDLE.ROOT / BUNDLE.FONTS / "OFL.txt").read_bytes(),
        )
        self.write(self.bundle / "python/LICENSE.txt", b"Python license")
        for name, version in wheels.items():
            folder = self.bundle / "python" / f"{name}-{version}.dist-info"
            self.write(folder / "METADATA", f"Name: {name}\nVersion: {version}\n\n".encode())
            self.write(folder / "licenses/COPYING", b"wheel license")

    @staticmethod
    def write(path, data):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    @staticmethod
    def write_tar(path, files):
        with tarfile.open(path, "w:xz" if path.suffix == ".xz" else "w:gz") as archive:
            for name, content in files.items():
                member = tarfile.TarInfo(name)
                member.size = len(content)
                archive.addfile(member, io.BytesIO(content))

    def pack(self):
        BUNDLE.pack(self.bundle, self.cache, self.lock_path, self.setup, self.output, self.openssl)

    def test_build_and_verify_sources(self):
        self.pack()
        BUNDLE.verify(self.output, self.version)
        path = self.output / BUNDLE.archive_name(self.version)
        with ZipFile(path) as archive:
            report = json.loads(archive.read("source-manifest.json"))
            self.assertEqual(report["openssl"], self.openssl)
            self.assertEqual(report["setup"]["sha256"], BUNDLE.digest(self.setup))
            self.assertIn("windows/installer/build-audio.sh", report["files"])
            self.assertIn("licenses/pyside6_essentials/licenses/COPYING", report["files"])
            for name, expected in report["files"].items():
                self.assertEqual(hashlib.sha256(archive.read(name)).hexdigest(), expected)
        self.setup.write_bytes(b"other setup")
        with self.assertRaisesRegex(ValueError, "passt nicht"):
            BUNDLE.verify(self.output, self.version)
        path.with_suffix(".zip.sha256").write_text("wrong checksum", encoding="ascii")
        with self.assertRaisesRegex(ValueError, "Prüfsumme"):
            BUNDLE.verify(self.output, self.version)

    def test_outer_digest_cannot_cover_changed_source_member(self):
        self.pack()
        path = self.output / BUNDLE.archive_name(self.version)
        with ZipFile(path) as old:
            members = {name: old.read(name) for name in old.namelist()}
        members["README.md"] = b"changed instructions"
        with ZipFile(path, "w") as archive:
            for name, data in members.items():
                archive.writestr(name, data)
        path.with_suffix(".zip.sha256").write_text(
            f"{BUNDLE.digest(path)}  {path.name}\n", encoding="ascii"
        )
        with self.assertRaisesRegex(ValueError, "Dateiprüfsumme"):
            BUNDLE.verify(self.output, self.version)

    def test_consistently_truncated_archive_fails_verification(self):
        self.pack()
        path = self.output / BUNDLE.archive_name(self.version)
        with ZipFile(path) as archive:
            members = {name: archive.read(name) for name in archive.namelist()}
        manifest = json.loads(members.pop("source-manifest.json"))
        for remove in ("ffmpeg", "qtbase", "license", "runtime", "all"):
            shortened = json.loads(json.dumps(manifest))
            if remove in {"ffmpeg", "qtbase"}:
                del shortened["files"][shortened["sources"].pop(remove)["archive"]]
            elif remove == "license":
                del shortened["files"]["licenses/cpython/LICENSE.txt"]
            elif remove == "runtime":
                shortened["runtime_files"].clear()
            else:
                del shortened["sources"]
                del shortened["runtime_files"]
                shortened["files"] = {
                    name: manifest["files"][name]
                    for name in ("README.md", "windows/installer/build-audio.sh")
                }
            with ZipFile(path, "w") as archive:
                archive.writestr("source-manifest.json", json.dumps(shortened))
                for name in shortened["files"]:
                    archive.writestr(name, members[name])
            path.with_suffix(".zip.sha256").write_text(
                f"{BUNDLE.digest(path)}  {path.name}\n", encoding="ascii"
            )
            with self.subTest(remove=remove), self.assertRaises(ValueError):
                BUNDLE.verify(self.output, self.version)

    def test_missing_wrong_version_or_nonpublic_source_is_rejected(self):
        missing = dict(self.lock)
        del missing["qtbase"]
        with self.assertRaisesRegex(ValueError, "Fehlend: qtbase"):
            BUNDLE.locked_sources(self.cache, missing, self.plan)
        for change in (
            {"version": "0.0.0"},
            {"url": "https://example.invalid/qtbase.tar.xz"},
            {"file": "../escape.tar.xz"},
        ):
            changed = {**self.lock, "qtbase": {**self.lock["qtbase"], **change}}
            with (
                self.subTest(change=change),
                self.assertRaisesRegex(ValueError, "passt nicht: qtbase"),
            ):
                BUNDLE.locked_sources(self.cache, changed, self.plan)
        file = self.cache / self.lock["qtbase"]["file"]
        file.write_bytes(b"wrong component")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            self.pack()

    def test_missing_wheel_license_breaks_packaging(self):
        old = next((self.bundle / "python").glob("shiboken6-*.dist-info/licenses/COPYING"))
        old.unlink()
        with self.assertRaisesRegex(ValueError, "Lizenztexte im Wheel fehlen: shiboken6"):
            self.pack()

    def test_changed_audio_binary_breaks_packaging(self):
        (self.bundle / "bin/ffmpeg.exe").write_bytes(b"another binary")
        with self.assertRaisesRegex(ValueError, "SHA-256 stimmt nicht: ffmpeg.exe"):
            self.pack()


if __name__ == "__main__":
    unittest.main()
