"""Repeat the v0.3 predecessor survey from a checkout containing both Git objects."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASE = "36d3524b028df19ca73c49cbf0e5b5c808522571"
MAP = "f424c9fc5ca9e4a49f4a66e855c746ad8548865f"


def run(*args, **kwargs):
    return subprocess.check_output(args, cwd=ROOT, text=True, **kwargs).strip()


def main():
    guide = run("git", "show", BASE + ":rivalt-handoff-v0.3/07-existing-implementation.md")
    paths = sorted(set(re.findall(r"\]\(\.\./([^):#]+)\)", guide)))
    if not paths:
        raise ValueError("empty predecessor inventory")
    for revision in (BASE, MAP):
        for path in paths:
            run("git", "cat-file", "-e", revision + ":" + path)
    changed = [path for path in paths if
               run("git", "rev-parse", BASE + ":" + path) != run("git", "rev-parse", MAP + ":" + path)]
    checks = [
        [sys.executable, "-B", "-m", "unittest", "discover", "-s", "tests/financial", "-p", pattern]
        for pattern in ("test_maker_curve_contract.py", "test_indexed_*.py")
    ]
    for command in checks:
        run(*command)
    with tempfile.TemporaryDirectory() as directory:
        scope = json.loads(run(sys.executable, "ops/ci-scope.py", env={
            **os.environ, "BASE_SHA": BASE + "^", "GITHUB_OUTPUT": str(Path(directory) / "scope")
        }))
    print(json.dumps({"schema": 1, "backend": "native-host", "revision": run("git", "rev-parse", "HEAD"),
                      "dirty": bool(run("git", "status", "--porcelain")), "handoff": BASE,
                      "source_map": MAP, "verified_paths": len(paths), "changed": changed,
                      "passed_commands": checks, "ci_scope_dry_run": scope["checks"]}, indent=2))


if __name__ == "__main__":
    main()
