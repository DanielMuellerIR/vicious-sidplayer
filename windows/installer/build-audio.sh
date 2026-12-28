#!/bin/bash
# Eigenständige Windows-Werkzeuge für Exporte und Dateianalyse, ohne externe Codecs.
set -euo pipefail
cd "$(dirname "$0")/../.."
repo=$PWD
pins=$(python3 - "$repo/windows/audio-sources.json" <<'PY'
import json
import sys
from pathlib import Path

data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
ffmpeg, toolchain = data["ffmpeg"], data["toolchain"]
print(ffmpeg["revision"], ffmpeg["file"], ffmpeg["url"], ffmpeg["sha256"],
      toolchain["name"], toolchain["file"], toolchain["url"], toolchain["sha256"])
PY
)
read -r revision ffmpeg_file ffmpeg_url ffmpeg_sha toolchain toolchain_file toolchain_url toolchain_sha <<< "$pins"
tools="$repo/build/windows-tools"
sources="$repo/build/windows-sources/ffmpeg"
out="$repo/build/windows-audio"
mkdir -p "$tools" "$sources" "$out/bin"
fetch() {
    if [[ ! -f $1 ]]; then
        curl --fail --location --retry 3 --proto '=https' "$2" -o "$1.part"
        mv "$1.part" "$1"
    fi
    echo "$3  $1" | shasum -a 256 -c -
}
fetch "$tools/$toolchain_file" "$toolchain_url" "$toolchain_sha"
fetch "$sources/$ffmpeg_file" "$ffmpeg_url" "$ffmpeg_sha"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
tar -xf "$tools/$toolchain_file"
tar -xf "$sources/$ffmpeg_file"
export PATH="$work/$toolchain/bin:$PATH" LC_ALL=C SOURCE_DATE_EPOCH=1798156800
cd "FFmpeg-$revision"
./configure --enable-cross-compile --target-os=mingw32 --arch=x86_64 \
    --cross-prefix=x86_64-w64-mingw32- --cc=x86_64-w64-mingw32-clang \
    --cxx=x86_64-w64-mingw32-clang++ --disable-autodetect --disable-network \
    --disable-x86asm --disable-doc --disable-debug --disable-ffplay --disable-gpl \
    --disable-nonfree --disable-vulkan --disable-cuda-llvm --extra-ldflags=-Wl,--no-insert-timestamp
make -j "${JOBS:-8}" ffmpeg.exe ffprobe.exe
cp ffmpeg.exe ffprobe.exe "$out/bin/"
cp COPYING.LGPLv2.1 "$out/LICENSE.txt"
cp "$work/$toolchain/LICENSE.TXT" "$out/LLVM-MinGW.txt"
cp "$work/$toolchain/x86_64-w64-mingw32/share/mingw32/"COPYING.*.txt "$out/"
cd "$out"
shasum -a 256 bin/*.exe *.txt
