"""Echter Desktop-Test im isolierten, eingebetteten Python des Windows-Pakets."""

from pathlib import Path
import runpy
import sys

tests = Path(__file__).resolve().parents[1] / "linux" / "tests"
sys.path.insert(0, str(tests))
sys.path.insert(0, str(Path(__file__).resolve().parent / "tests"))
suite = sys.argv.pop(3) if len(sys.argv) > 3 else "gui_smoke"
if suite not in (
    "gui_smoke",
    "scope_animation",
    "large_library",
    "update_gui",
    "desktop_regressions",
):
    raise ValueError(suite)
runpy.run_path(str(tests / f"{suite}.py"), run_name="__main__")
