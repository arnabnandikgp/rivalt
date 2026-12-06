"""Build a research workspace from the checked-out release sources and reviewed overlay."""

import hashlib
from pathlib import Path
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / ".local/r025/source"
OUT.mkdir(parents=True, exist_ok=True)
for path in ["Cargo.toml", "Cargo.lock"]:
    shutil.copyfile(ROOT / path, OUT / path)
for path in [
    "programs/clearing",
    "programs/maker",
    "crates/financial-core",
    "crates/maker-interface",
    "tests/fixtures/test-oracle",
    "research/r02/phase3",
]:
    (OUT / path).mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / path / "Cargo.toml", OUT / path / "Cargo.toml")
    for directory in ["src", "tests"]:
        if (ROOT / path / directory).exists():
            shutil.copytree(
                ROOT / path / directory, OUT / path / directory, dirs_exist_ok=True
            )
for module in ["research.rs", "surfaces.rs"]:
    shutil.copyfile(HERE / module, OUT / "programs/clearing/src/execution" / module)
subprocess.run(
    ["patch", "-s", "-F", "0", "-p1", "-i", str(HERE / "integration.patch")],
    cwd=OUT,
    check=True,
)
for line in (HERE / "overlay.sha256").read_text().splitlines():
    digest, path = line.split(None, 1)
    assert hashlib.sha256((OUT / path).read_bytes()).hexdigest() == digest, path
print(OUT)
