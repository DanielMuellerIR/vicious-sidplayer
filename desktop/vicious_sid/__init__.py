"""Gemeinsame Qt-Oberfläche für Linux und Windows."""

import sys

WINDOWS = sys.platform == "win32"
SANS = "Segoe UI" if WINDOWS else "Liberation Sans"
MONO = "Consolas" if WINDOWS else "Liberation Mono"
