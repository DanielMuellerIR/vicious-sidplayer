#!/usr/bin/env python3
"""Sprachwahl und die Linux-Textressourcen ohne Qt-Laufzeit prüfen."""

import ast
from pathlib import Path
from string import Formatter
import subprocess
import sys
import unittest
from unittest.mock import patch

DESKTOP = Path(__file__).resolve().parents[2] / "desktop"
sys.path.insert(0, str(DESKTOP))
from vicious_sid.localization import ENGLISH, queue_display_name, select_language  # noqa: E402


class LocalizationTests(unittest.TestCase):
    def test_only_the_first_preferred_language_applies(self):
        cases = [
            ({}, "en"),
            ({"LANG": "de_AT.UTF-8"}, "de"),
            ({"LANG": "de-DE"}, "de"),
            ({"LANG": "DE@euro"}, "de"),
            ({"LANG": "en_GB.UTF-8"}, "en"),
            ({"LANG": "fr_FR.UTF-8"}, "en"),
            ({"LANG": "de_DE", "LANGUAGE": "fr:de"}, "en"),
            ({"LANG": "en_US", "LANGUAGE": ":de_CH:en"}, "de"),
            ({"LANG": "de_DE", "LC_MESSAGES": "it_IT"}, "en"),
            ({"LANG": "fr_FR", "LC_MESSAGES": "fr_FR", "LC_ALL": "de_DE"}, "de"),
            ({"LANG": "de_DE", "LC_ALL": "C.UTF-8", "LANGUAGE": "de"}, "en"),
            ({"LANG": "POSIX", "LANGUAGE": "de"}, "en"),
        ]
        for environment, expected in cases:
            with self.subTest(environment=environment):
                self.assertEqual(select_language(environment), expected)

    def test_language_is_selected_at_process_start(self):
        program = """
import os
from vicious_sid.localization import tr
os.environ.update(LANG="de_DE", LANGUAGE="de")
print(tr("Schließen"))
print(tr("Noch {time}", time="0:15"))
"""
        for locale, language, expected in [
            ("de_AT.UTF-8", "de", "Schließen\nNoch 0:15\n"),
            ("fr_FR.UTF-8", "fr:de", "Close\n0:15 remaining\n"),
        ]:
            with self.subTest(locale=locale, language=language):
                result = subprocess.run(
                    [sys.executable, "-B", "-c", program],
                    cwd=DESKTOP,
                    env={"LANG": locale, "LANGUAGE": language, "PYTHONUTF8": "1"},
                    text=True,
                    capture_output=True,
                    check=True,
                )
                self.assertEqual(result.stdout, expected)

    def test_only_system_queue_names_follow_the_language(self):
        for language, stored, expected in [
            ("de", "Favorite subtunes", "Lieblings-Subtunes"),
            ("en", "Lieblings-Subtunes", "Favorite Subtunes"),
        ]:
            with (
                self.subTest(language=language),
                patch("vicious_sid.localization.LANGUAGE", language),
            ):
                queue = {"kind": "savedList", "name": stored}
                self.assertEqual(queue_display_name(queue), stored)
                self.assertEqual(queue_display_name({**queue, "localizeName": True}), expected)
                library = {"kind": "library", "name": "Library"}
                self.assertEqual(
                    queue_display_name(library), "Bibliothek" if language == "de" else "Library"
                )

    def test_catalog_matches_call_sites_and_keeps_placeholders(self):
        def choices(node):
            if isinstance(node, ast.IfExp):
                return choices(node.body) | choices(node.orelse)
            self.assertIsInstance(node, ast.Constant)
            return {node.value}

        used = set()
        for path in (DESKTOP / "vicious_sid").glob("*.py"):
            for node in ast.walk(ast.parse(path.read_text(encoding="utf-8"))):
                if (
                    isinstance(node, ast.Call)
                    and isinstance(node.func, ast.Name)
                    and node.func.id == "tr"
                ):
                    used.update(choices(node.args[0]))
        self.assertEqual(used, ENGLISH.keys())

        formatter = Formatter()
        for german, english in ENGLISH.items():
            with self.subTest(german=german):
                self.assertCountEqual(
                    [field for _, field, _, _ in formatter.parse(german) if field],
                    [field for _, field, _, _ in formatter.parse(english) if field],
                )


if __name__ == "__main__":
    unittest.main()
