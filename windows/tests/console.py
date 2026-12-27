"""CLI-Verträge mit eigener Windows-Konsole und absichtlich blockierter Pipe."""

import argparse
import ctypes
from ctypes import wintypes
import msvcrt
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import time
import wave

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "linux" / "tests"))
from fixtures import write_sid  # noqa: E402


def console(cli, source):
    # Die Testkonsole gehört nur diesem Test und seinen Kindern.
    api = ctypes.windll.kernel32
    api.FreeConsole()
    if not api.AllocConsole():
        raise ctypes.WinError()
    try:
        with open("CONIN$", "rb", buffering=0) as keyboard:
            handle = wintypes.HANDLE(msvcrt.get_osfhandle(keyboard.fileno()))
            for ctrl_break in (False, True):
                child = subprocess.Popen(
                    [cli, source, "--stdout"],
                    stdin=keyboard,
                    creationflags=subprocess.CREATE_NEW_PROCESS_GROUP,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                )
                try:
                    time.sleep(1)
                    assert child.poll() is None
                    if ctrl_break:
                        if not api.GenerateConsoleCtrlEvent(1, child.pid):
                            raise ctypes.WinError()
                    else:
                        for vk, char in [(32, 32), (32, 32), (39, 0), (37, 0), (81, 113)]:
                            record = struct.pack("<H2xIHHHHI", 1, 1, 1, vk, 0, char, 0)
                            written = wintypes.DWORD()
                            if not api.WriteConsoleInputW(handle, record, 1, ctypes.byref(written)):
                                raise ctypes.WinError()
                            assert written.value == 1
                            time.sleep(0.1)
                    assert child.wait(10) == 0
                    stderr = child.stderr.read()
                    if not ctrl_break:
                        assert b"2/3" in stderr and b"1/3" in stderr, stderr[-220:]
                finally:
                    if child.poll() is None:
                        child.kill()
                        child.wait()
                    child.stdout.close()
                    child.stderr.close()
    finally:
        api.FreeConsole()


def check(binary, work):
    cli, checker = binary / "vicious-sid.exe", binary / "sidcheck.exe"
    source = write_sid(work / "Test ä.sid")
    for args, code in (
        ([cli, "--help"], 0),
        ([cli, source, "--clock", "unknown"], 1),
        ([cli, source, "--seconds", "-1"], 1),
        ([checker], 2),
    ):
        result = subprocess.run(args, capture_output=True, timeout=10)
        assert result.returncode == code and not result.stdout and result.stderr, (args, result)
    data = []
    for clock in ("pal", "ntsc"):
        output = work / f"{clock}.wav"
        subprocess.run(
            [cli, source, "--subtune", "1", "--wav", output, "--seconds", "1", "--clock", clock],
            capture_output=True,
            timeout=10,
            check=True,
        )
        with wave.open(str(output)) as reader:
            assert reader.getframerate() == reader.getnframes() == 44100
            data.append(reader.readframes(44100))
    assert data[0] != data[1]
    subprocess.run([checker, source, "4096", "3"], capture_output=True, timeout=10, check=True)
    subprocess.run(
        [checker, source, "--wav", work / "test.wav", "1", "2"],
        capture_output=True,
        timeout=10,
        check=True,
    )
    pipe = subprocess.Popen(
        [cli, source, "--stdout"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    try:
        assert len(pipe.stdout.read(1024)) == 1024
        pipe.stdout.close()
        assert pipe.wait(8) == 0
    finally:
        if pipe.poll() is None:
            pipe.kill()
            pipe.wait()
        pipe.stderr.close()
    print("OK CLI, WAV, Subtunes, PAL/NTSC, Exitcodes und geschlossene Pipe", flush=True)
    console(cli, source)
    print("OK Tasten, Pfeile, Abbruch und volle Pipe", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    with tempfile.TemporaryDirectory() as work:
        check(parser.parse_args().bundle.resolve() / "bin", Path(work))
