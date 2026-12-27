"""Prüft das JavaScript im tatsächlich gebündelten HTML."""

import importlib.util
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location(
    "player_build", Path(__file__).resolve().parents[1] / "build.py"
)
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


class JavaScriptBuildTests(unittest.TestCase):
    def delivered_script(self, minify, edit_sources=None):
        with tempfile.TemporaryDirectory(prefix="vicious-build-test-") as temporary:
            stage = Path(temporary)
            for name in [
                "sid-format.js",
                "sid-player-worklet.js",
                "sid-loop-worker.js",
                "sidplayer.js",
                "VERSION",
                "LICENSE",
            ]:
                shutil.copyfile(builder.HERE / name, stage / name)
            shutil.copytree(builder.SRC_DIR, stage / "src")
            if edit_sources is not None:
                edit_sources(stage)
            with (
                patch.object(builder, "HERE", stage),
                patch.object(builder, "SRC_DIR", stage / "src"),
            ):
                html = builder.build(minify=minify).read_text()
            license_text = (stage / "LICENSE").read_text(encoding="utf-8")
            self.assertTrue(html.endswith(f"</html>\n<!--\n{license_text}-->\n"))
        scripts = re.findall(r"<script>(.*?)</script>", html, re.S)
        self.assertEqual(len(scripts), 1)
        return scripts[0]

    def test_complete_single_file_javascript_parses_in_both_modes(self):
        for minify in [False, True]:
            with self.subTest(minify=minify):
                result = subprocess.run(
                    ["node", "--check", "-"],
                    input=self.delivered_script(minify),
                    text=True,
                    capture_output=True,
                )
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_regex_and_nested_templates_survive_page_worklet_and_loop_worker(self):
        source = r"""const mode = 'NTSC';
const labels = [' (AUTO)', "a : b / c", 'it\'s (a test)', `Clock: ${mode} // [AUTO]`];
console.log(JSON.stringify([/[//]/.test('/'), /[/*]/.test('*'), `a ${`b // c ${mode}`} d`, labels]));
"""

        def insert_probe(stage):
            for name in ["sidplayer.js", "sid-player-worklet.js"]:
                path = stage / name
                path.write_text(
                    source
                    + "if (globalThis.probeOnly) throw new Error('probe complete');\n"
                    + path.read_text()
                )

        # Worklet und Worker sind JS-Strings innerhalb desselben HTML-Scripts.
        # Der erste Probe-Aufruf beendet nur das DOM-freie Test-Script vor dem App-Start.
        statement = """globalThis.probeOnly = true;
for (const probe of [
  () => eval(WORKLET_SOURCE),
  () => eval(LOOP_WORKER_SOURCE)
]) {
  try { probe(); } catch (error) { if (error.message !== 'probe complete') throw error; }
}
"""
        harness = """try {
%s
} catch (error) { if (error.message !== 'probe complete') throw error; }
"""
        expected = subprocess.check_output(["node", "-"], input=source, text=True)
        for minify in [False, True]:
            with self.subTest(minify=minify):
                script = self.delivered_script(minify, edit_sources=insert_probe)
                before_page = script.index("const WORKLET_URL")
                actual = subprocess.check_output(
                    ["node", "-"],
                    input=harness % (script[:before_page] + statement + script[before_page:]),
                    text=True,
                )
                self.assertEqual(actual, expected * 3)


if __name__ == "__main__":
    unittest.main()
