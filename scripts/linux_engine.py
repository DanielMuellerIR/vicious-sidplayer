#!/usr/bin/env python3
"""Prüft die ELF-Zielarchitektur einer Linux-Audio-Engine."""

import argparse
from pathlib import Path
import sys


def matches_elf_header(header, architecture):
    machines = {"x86_64": 62, "aarch64": 183}
    return (
        len(header) == 64
        and header[:7] == b"\x7fELF\x02\x01\x01"
        and architecture in machines
        and int.from_bytes(header[18:20], "little") == machines[architecture]
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("engine", type=Path)
    parser.add_argument("architecture")
    args = parser.parse_args()
    with args.engine.open("rb") as engine:
        if not matches_elf_header(engine.read(64), args.architecture):
            sys.exit(f"Die Audio-Engine ist kein 64-Bit-Linux-ELF für {args.architecture}.")
