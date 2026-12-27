#!/usr/bin/env python3
"""
build.py — bündelt alle Quellen zu einer einzigen vicious-sid-player.html.

Quelldateien:
    sid-format.js              Gemeinsamer Headerparser
    sidplayer.js                Client-Wrapper (ES-Modul)
    sid-player-worklet.js       AudioWorklet-CPU- & SID-Emulator
    src/styles.css              UI-Styles
    src/body.html               Body-Markup
    src/localization.js         Sprachwahl und Übersetzungen der Oberfläche
    src/listening.js            Hoerfolgen und lokale Metadatenablage
    src/history.js              Verlauf, Lesezeichen und persoenliche Notizen
    src/collection.js           Portables Sammlungsformat, Identitaet und Merge
    src/personal-storage.js     Wiederherstellbarer Browser-Speicher
    src/analysis.js             Sitzungsgebundene Mute-/Solo-Regeln
    src/history-ui.js           Bedienung der persoenlichen Daten
    src/listening-ui.js         Sammlungsansichten und Listenbedienung
    src/collection-ui.js        Import, Export und konkrete Konfliktvorschau
    src/app.js                  App-Logik (DOM-Wiring, Drag&Drop, …)

"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).parent
SRC_DIR = HERE / "src"


# ─────────────────────────────────────────────────────────────────────────────
# Minifizierer
# ─────────────────────────────────────────────────────────────────────────────


def minify_css(src: str) -> str:
    """CSS minifizieren."""
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.DOTALL)
    src = re.sub(r"\s*([{}:;,>])\s*", r"\1", src)
    src = src.replace(";}", "}")
    src = re.sub(r"\s+", " ", src)
    return src.strip()


def minify_html(src: str) -> str:
    """HTML minifizieren."""
    src = re.sub(r"<!--.*?-->", "", src, flags=re.DOTALL)
    src = re.sub(r">\s+<", "><", src)
    src = re.sub(r"\s+", " ", src)
    return src.strip()


# ─────────────────────────────────────────────────────────────────────────────
# Bündelung
# ─────────────────────────────────────────────────────────────────────────────


def inline_sid_exports(source: str) -> str:
    """Behält die SID-Schnittstelle separat als ES-Modul nutzbar."""
    pattern = r"^export (?=(?:function (?:inspectSIDFile|parseSidHeader|sidFileDiagnostic)\(|class SidPlayer \{))"
    return re.sub(pattern, "", source, flags=re.MULTILINE)


def bundle_application() -> str:
    loader = (SRC_DIR / "web-modules.js").read_text()
    factories = []
    for path in sorted(SRC_DIR.glob("*.js")):
        if path.name != "web-modules.js":
            factories.append(
                f"{json.dumps('./' + path.name)}: (require, exports) => {{\n{path.read_text()}\n}}"
            )
    dependencies = """
    './sid': { SidPlayer, parseSidHeader, sidFileDiagnostic },
    './audio-assets': { workletURL: WORKLET_URL, loopWorkerSource: LOOP_WORKER_SOURCE },
"""
    return f"{loader}\nwebModuleLoader({{ {', '.join(factories)} }}, {{ {dependencies} }})('./app.js');"


def build(minify: bool = True) -> Path:
    """Baut die finale sidplayer.html."""
    format_src = inline_sid_exports((HERE / "sid-format.js").read_text())

    def inline_format(name: str) -> str:
        source = (HERE / name).read_text()
        statement = "import { inspectSIDFile } from './sid-format.js';\n"
        if source.count(statement) != 1:
            raise ValueError(
                f"{name}: gemeinsamer SID-Parser-Import fehlt oder ist mehrfach vorhanden"
            )
        return format_src + "\n" + source.replace(statement, "", 1)

    worklet_src = inline_format("sid-player-worklet.js")
    loop_worker_src = (
        "let sampleRate=44100;\n"
        + worklet_src.split("\nclass SidPlayerWorklet")[0]
        + (HERE / "sid-loop-worker.js").read_text()
    )
    sidplayer_src = inline_format("sidplayer.js")
    css_src = (SRC_DIR / "styles.css").read_text()
    body_src = (SRC_DIR / "body.html").read_text()
    app_src = bundle_application()

    # Version einpflegen
    version = (HERE / "VERSION").read_text().strip()
    body_src = body_src.replace("{{VERSION}}", version)

    sidplayer_src = inline_sid_exports(sidplayer_src)

    if minify:
        css_src = minify_css(css_src)
        body_src = minify_html(body_src)

    # JavaScript bleibt unverändert, damit Literale und automatische
    # Semikolon-Einfügung dieselbe Bedeutung wie in der Quelle behalten.
    inline_js = f"{sidplayer_src}\n{app_src}\n"
    if re.search(r"</script(?=[\s/>])", inline_js, re.IGNORECASE):
        raise ValueError("JS-Quelle enthält ein schließendes HTML-Script-Tag")
    worklet_literal = json.dumps(worklet_src).replace("<", r"\u003c")
    loop_worker_literal = json.dumps(loop_worker_src).replace("<", r"\u003c")
    license_text = (HERE / "LICENSE").read_text(encoding="utf-8")

    html = (
        "<!doctype html>"
        '<html lang="en">'
        "<head>"
        '<meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        "<title>Vicious SID Player</title>"
        f"<style>{css_src}</style>"
        "</head>"
        "<body>"
        f"{body_src}"
        '<script>(() => {\n"use strict";\n'
        f"const WORKLET_SOURCE={worklet_literal};\n"
        f"const LOOP_WORKER_SOURCE={loop_worker_literal};\n"
        "const WORKLET_URL='data:application/javascript;charset=utf-8,'+encodeURIComponent(WORKLET_SOURCE);"
        f"{inline_js}"
        "\n})();</script>"
        "</body>"
        "</html>"
        f"\n<!--\n{license_text}-->\n"
    )

    out = HERE / "vicious-sid-player.html"
    out.write_text(html)
    return out


def main(argv: list[str]) -> int:
    minify = "--no-min" not in argv and "--no-minify" not in argv
    out = build(minify=minify)
    size = out.stat().st_size
    mode = "HTML/CSS komprimiert" if minify else "unminifiziert"
    print(f"Geschrieben: {out} ({size:,} Bytes, {mode})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
