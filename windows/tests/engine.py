"""Echte Windows-Binärdateien mit nichtmusikalischen, synthetischen Testdaten prüfen."""

import argparse
import json
from pathlib import Path
import queue
import subprocess
import sys
import tempfile
import threading
import time
import wave

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "linux" / "tests"))
from fixtures import write_sid  # noqa: E402


def check(bundle, work):
    binary = bundle / "bin"
    music = work / "Ä – Musik"
    source = write_sid(music / "Grüße.sid", 3, "Synthetic Ä")
    cli = binary / "vicious-sid.exe"
    raw = subprocess.run(
        [cli, source, "--seconds", "1", "--stdout"], capture_output=True, timeout=15, check=True
    ).stdout
    assert len(raw) in (44100 * 4, 48000 * 4) and any(raw)
    dump = work / "register.json"
    subprocess.run([binary / "sidcheck.exe", source, "--dump", dump, "1"], timeout=15, check=True)
    assert json.loads(dump.read_bytes())
    output = work / "Exporte"
    output.mkdir()
    engine = subprocess.Popen(
        [
            binary / "vicious-sid-desktop-engine.exe",
            "--root",
            music,
            "--support-dir",
            work / "Daten",
        ],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
    )
    lines = queue.Queue()

    def receive():
        for line in engine.stdout:
            lines.put(line)
        lines.put(None)

    threading.Thread(target=receive, daemon=True).start()

    def send(op, **kwargs):
        engine.stdin.write((json.dumps(dict(op=op, **kwargs), ensure_ascii=False) + "\n").encode())
        engine.stdin.flush()

    def wait(predicate, label):
        deadline = time.monotonic() + 20
        last = {}
        while time.monotonic() < deadline:
            send("snapshot", visuals=False)
            raw = lines.get(timeout=5)
            assert raw, "Unerwartetes Prozessende"
            message = json.loads(raw)
            assert message["event"] != "error", message
            if message["event"] == "state":
                last = message
                assert not last.get("error"), last["error"]
                assert not last["export"].get("error"), last["export"]
                if predicate(last):
                    return last
            time.sleep(0.06)
        raise AssertionError((label, last.get("export"), last.get("state")))

    try:
        wait(lambda s: s.get("elapsed", 0) > 0.1, "WASAPI")
        send("pause")
        wait(lambda s: s["state"] == "Paused", "Pause")
        for fmt in ("wav", "flac", "m4a"):
            send("exportPrepare", scope="subtune")
            wait(lambda s: s["export"]["state"] == "ready", "Exportvorbereitung")
            send("exportDuration", value="1")
            send("exportFormat", value=fmt)
            wait(lambda s: s["export"]["format"] == fmt and s["export"]["canExport"], fmt)
            send("export", directory=str(output), mix="full", quality=192000)
            wait(lambda s: s["export"]["state"] == "finished", fmt)
            print("Export", fmt, flush=True)
        (wav,) = output.glob("*.wav")
        with wave.open(str(wav)) as reader:
            assert reader.getframerate() == 44100 and reader.getnchannels() == 2
            assert reader.getnframes() == 44100
            samples = reader.readframes(44100)
        (flac,) = output.glob("*.flac")
        decoded = subprocess.check_output(
            [binary / "ffmpeg.exe", "-v", "error", "-i", flac, "-f", "s16le", "-"], timeout=15
        )
        assert samples == decoded
        (aac,) = output.glob("*.m4a")
        report = json.loads(
            subprocess.check_output(
                [
                    binary / "ffprobe.exe",
                    "-v",
                    "error",
                    "-show_format",
                    "-show_streams",
                    "-of",
                    "json",
                    aac,
                ],
                timeout=15,
            )
        )
        assert "Synthetic" in report["format"]["tags"]["title"]
        assert report["streams"][0]["channels"] == 2
        assert abs(float(report["streams"][0]["duration"]) - 1) < 0.03
        send("audit")
        wait(lambda s: (s.get("collection") or {}).get("hasReport"), "Sammlungsprüfung")
        audit = work / "Prüfbericht.json"
        send("auditExport", path=str(audit))
        wait(lambda s: audit.exists(), "Bericht")
        assert json.loads(audit.read_bytes())
        send("quit")
        assert engine.wait(5) == 0
    finally:
        if engine.poll() is None:
            engine.kill()
            engine.wait(5)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    with tempfile.TemporaryDirectory() as work:
        check(parser.parse_args().bundle.resolve(), Path(work))
    print("Windows-Engine OK")
