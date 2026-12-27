"""Längere Wiedergabe mit parallelen UI-Aktionen, Scan und Export auf Windows."""

import argparse
import json
import os
from pathlib import Path
import sys
import tempfile
import time
from PySide6.QtTest import QTest
from PySide6.QtWidgets import QApplication
from vicious_sid.bridge import Engine
from vicious_sid.window import PlayerWindow

sys.path.insert(0, str(Path(__file__).resolve().parent))
from metrics import usage  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "linux" / "tests"))
from fixtures import write_sid  # noqa: E402


def run(bundle, root, duration):
    app = QApplication([])
    app.setStyle("Fusion")
    music = root / "music"
    out = root / "output"
    out.mkdir()
    sample = write_sid(music / "Reference.sid")
    # Stumme Test-Routine. Die Audioausgabe bleibt durchgehend in Betrieb.
    data = sample.read_bytes().replace(bytes.fromhex("a90f8d18d4"), bytes.fromhex("a9008d18d4"))
    sample.write_bytes(data)
    for i in range(100):
        (music / f"Signal {i}.sid").write_bytes(data)
    engine = Engine(
        bundle / "bin/vicious-sid-desktop-engine",
        ["--support-dir", str(root / "profile"), "--root", str(music)],
    )
    window = PlayerWindow(engine, bundle / "resources", (bundle / "VERSION").read_text().strip())
    failures = []
    engine.failed.connect(failures.append)
    window.show()

    def wait(test, seconds=15):
        limit = time.monotonic() + seconds
        while not test():
            QTest.qWait(50)
            assert not failures and time.monotonic() < limit, (failures, window.state.get("error"))

    try:
        wait(lambda: window.state.get("elapsed", 0) > 0.1)
        # Persönliche Endzeiten sind auf eine Stunde begrenzt. Danach läuft
        # die Folge automatisch mit dem nächsten Testtitel weiter.
        end = min(3600, duration + 60)
        window.send("endTime", value=str(end))
        wait(lambda: window.state.get("duration") == end)
        start = time.monotonic()
        cycle = 0
        while time.monotonic() - start < duration:
            window.send("rescan")
            window.sidebar.search.setText("Signal")
            QTest.qWait(450)
            window.sidebar.search.clear()
            window.toggle_mini()
            window.send("exportPrepare", scope="subtune")
            wait(lambda: window.state["export"]["state"] == "ready")
            window.send("exportDuration", value="1")
            window.send("export", directory=str(out), mix="full", quality=192000)
            wait(lambda: window.state["export"]["state"] == "finished")
            for output in out.glob("*.wav"):
                output.unlink()
            cycle += 1
            print(
                json.dumps(
                    dict(
                        cycle=cycle,
                        seconds=round(time.monotonic() - start, 1),
                        position=window.state["elapsed"],
                        gui=usage(os.getpid()),
                        engine=usage(engine.process.processId()),
                        queue=engine.process.bytesToWrite(),
                        emptyBuffers=window.state["emptyBufferCount"],
                    )
                ),
                flush=True,
            )
            until = min(start + cycle * 60, start + duration)
            while time.monotonic() < until:
                QTest.qWait(500)
                assert window.state["state"] == "Playing" and not failures, failures
                assert not window.state.get("error"), window.state.get("error")
        print(
            "OK",
            window.state["elapsed"],
            time.monotonic() - start,
            window.state["emptyBufferCount"],
        )
    finally:
        window.close()
        engine.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--seconds", type=int, default=3600)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as work:
        run(args.bundle.resolve(), Path(work), args.seconds)
