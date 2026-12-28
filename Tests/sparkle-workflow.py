#!/usr/bin/env python3
"""Originalen Release-Guard mit simulierten GitHub-Antworten ausführen."""

import json
import os
from pathlib import Path
import subprocess
import tempfile

repo = Path(__file__).resolve().parent.parent
workflow = json.loads(
    subprocess.check_output(
        [
            "ruby",
            "-r",
            "yaml",
            "-r",
            "json",
            "-e",
            "puts JSON.generate(YAML.load_file(ARGV[0]))",
            str(repo / ".github/workflows/publish-appcast.yml"),
        ],
        text=True,
    )
)
steps = workflow["jobs"]["appcast"]["steps"]
for job in workflow["jobs"].values():
    tools = next(step for step in job["steps"] if step.get("name") == "Check out publication tools")
    assert tools["with"] == {
        "ref": "${{ github.workflow_sha }}",
        "path": "workflow-tools",
        "persist-credentials": False,
    }
guard = next(step["run"] for step in steps if step["name"] == "Verify latest stable release")
with tempfile.TemporaryDirectory(prefix="vicious-sparkle-workflow-") as temporary:
    root = Path(temporary)
    (root / "VERSION").write_text("1.9.26\n")
    # Der alte Tag hat keine Publikationswerkzeuge. Sie stammen aus dem
    # separaten Checkout des Workflow-Commits.
    tools = root / "workflow-tools"
    (tools / "scripts").mkdir(parents=True)
    selector = Path("scripts/latest-update-channels.py")
    (tools / selector).write_bytes((repo / selector).read_bytes())
    for name in (
        "Select channels and preserve previous signed feeds",
        "Recheck latest stable release before deployment",
    ):
        step = next(step["run"] for step in steps if step.get("name") == name)
        assert "workflow-tools/scripts/preserve-update-channel.py" in step
    gh = root / "gh"
    gh.write_text("""#!/bin/bash
set -eu
case "$1" in
  release) printf '%s\\n' "$TEST_RELEASE_STATE" ;;
  api) printf '%s\\n' "$TEST_HISTORY" ;;
  *) exit 1 ;;
esac
""")
    git = root / "git"
    git.write_text("""#!/bin/bash
set -eu
if [[ "$2" == HEAD ]]; then
  printf '%s\\n' "$TEST_HEAD"
else
  printf '%s\\n' release-commit
fi
""")
    gh.chmod(0o755)
    git.chmod(0o755)
    base = dict(
        os.environ,
        PATH=str(root) + os.pathsep + os.environ["PATH"],
        RELEASE_TAG="v1.9.26",
        GITHUB_REPOSITORY="example/player",
        TEST_RELEASE_STATE="false\tfalse",
        TEST_HISTORY=json.dumps(["v1.9.26", ["Player.dmg"]]),
        TEST_HEAD="release-commit",
    )
    cases = [
        ("latest stable release", {}, True),
        ("draft", {"TEST_RELEASE_STATE": "true\tfalse"}, False),
        ("prerelease", {"TEST_RELEASE_STATE": "false\ttrue"}, False),
        ("older release", {"TEST_HISTORY": json.dumps(["v1.9.27", ["Player.dmg"]])}, False),
        ("empty release", {"TEST_HISTORY": json.dumps(["v1.9.26", []])}, False),
        ("wrong checkout", {"TEST_HEAD": "other-commit"}, False),
        ("wrong version", {"RELEASE_TAG": "v1.9.25"}, False),
        ("malformed tag", {"RELEASE_TAG": "v1.9.26-rc1"}, False),
        ("CLI release dispatched manually", {"RELEASE_TAG": "cli-v1.9.26"}, False),
        ("missing release state", {"TEST_RELEASE_STATE": ""}, False),
    ]
    for name, changes, succeeds in cases:
        result = subprocess.run(
            ["bash", "-c", guard], cwd=root, env=dict(base, **changes), capture_output=True
        )
        assert (result.returncode == 0) == succeeds, name
    releases = [
        ["v1.9.26", ["Player.dmg", "vicious-sid-player-1.9.26-linux-x86_64.tar.gz"]],
        ["v1.9.27", ["ViciousSIDPlayer-1.9.27-windows-x64.exe"]],
        ["v1.9.100", ["Player.dmg"]],
    ]
    for order in (releases, reversed(releases)):
        cli = ["cli-v1.9.101", ["vicious-sid_1.9.101_amd64.deb"]]
        history = "\n".join(map(json.dumps, [cli, *order]))
        for tag, channel in zip(releases, ("linux", "windows", "macos")):
            result = subprocess.check_output(
                ["python3", tools / selector, tag[0]], cwd=root, input=history, text=True
            )
            assert result.strip() == channel, result
    for step in steps:
        if "run" in step:
            subprocess.run(["bash", "-n"], input=step["run"], text=True, check=True)
print(f"{len(cases)} Release-Guard-Prüfungen und Workflow-Syntax bestanden.")
