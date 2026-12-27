"""Sammlungen zwischen echten Desktop-Engines über eine reine JSON-Datei tauschen."""

import argparse
import json
from pathlib import Path
import queue
import subprocess
import sys
import tempfile
import threading
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "linux" / "tests"))
from fixtures import write_sid  # noqa: E402


def transfer(engine, work, source, target):
    music = work / "Musik"
    track = write_sid(music / "Archiv" / "Grüße.sid")
    track.write_bytes(
        track.read_bytes().replace(bytes.fromhex("a90f8d18d4"), bytes.fromhex("a9008d18d4"))
    )
    lines = queue.Queue()
    note = "Grüße aus dem Archiv 🎧"
    with subprocess.Popen(
        [engine, "--root", music, "--support-dir", work / "Vicious SID Player"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
    ) as process:

        def read():
            for line in process.stdout:
                lines.put(line)
            lines.put(None)

        threading.Thread(target=read, daemon=True).start()

        def send(op, **kwargs):
            process.stdin.write((json.dumps(dict(op=op, **kwargs)) + "\n").encode())
            process.stdin.flush()

        def wait(predicate, label):
            deadline = time.monotonic() + 15
            while time.monotonic() < deadline:
                send("snapshot", visuals=False)
                raw = lines.get(timeout=5)
                assert raw, label
                state = json.loads(raw)
                assert state["event"] != "error", state
                if state["event"] == "state":
                    assert not state.get("error"), state["error"]
                    if predicate(state):
                        return
                time.sleep(0.05)
            raise TimeoutError(label)

        try:
            wait(lambda s: s.get("elapsed", 0) > 0, "Start")
            send("pause")
            if source:
                send("collectionImport", path=str(source))
                wait(lambda s: s.get("collection", {}).get("canApply"), "Vorschau")
                send("collectionApply")
            else:
                send("favorite", id="Archiv/Grüße.sid")
                send("note", text=note)
            wait(lambda s: note in str(s.get("history", {}).get("notes")), "Notizen")
            send("collectionExport", path=str(target))
            wait(lambda _: target.is_file(), "Export")
            result = json.loads(target.read_bytes())
            assert result["favorites"] and result["notes"]
            assert "Archiv/Grüße.sid" in str(result["favorites"])
            assert note in str(result["notes"])
            send("quit")
            assert process.wait(5) == 0
        finally:
            if process.poll() is None:
                process.kill()
    print("Sammlung OK", target.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("engine", type=Path)
    parser.add_argument("target", type=Path)
    parser.add_argument("--source", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as work:
        transfer(
            args.engine, Path(work), args.source and args.source.resolve(), args.target.resolve()
        )
