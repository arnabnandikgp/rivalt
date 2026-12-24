"""One fresh loopback validator per run. Keep signed evidence, discard only the temporary ledger."""

import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

os.chdir(Path(__file__).resolve().parents[2])
mode, name, port = sys.argv[1:]
assert mode in ("control", "candidate", "eager")
assert re.fullmatch("[a-z0-9_-]+", name) and 1024 < int(port) < 65000
run = Path(".local") / name
run.parent.mkdir(exist_ok=True)
assert not run.exists()
image = Path("target/control" if mode == "control" else "target/gpr16").resolve()
subprocess.run(["shasum", "-a", "256", "-c", "artifacts.sha256"], cwd=image, check=True)
script = Path("ops/v03-native-pages.sh").read_text()
assert script.count("$RIVALT_RUN_DIR/ledger") == 2
script = script.replace('cd "$(dirname "$0")/.."', 'cd "$PWD"').replace(
    "$RIVALT_RUN_DIR/ledger", "$TEMP_BANK/ledger"
)
script = script.replace('if [[ -n "${RIVALT_GPR3:-}" ]]; then exit 0; fi', "exit 0")
env = dict(
    os.environ,
    RIVALT_CLEARING_SCHEMA="7",
    RIVALT_UNIFIED="1",
    RIVALT_GPR16=mode,
    RIVALT_RUN_DIR=str(run),
    RIVALT_RPC_PORT=port,
    RIVALT_V03_ELF=str(image / "rivalt_v03_clearing.so"),
    RIVALT_MAKER_A_ELF=str(image / "maker-a.so"),
    RIVALT_MAKER_B_ELF=str(image / "maker-b.so"),
    RIVALT_V03_ORACLE_ELF=str(image / "rivalt_v03_test_oracle.so"),
)
for flag in "FINE EXACT_LANE COHORT_PAGES CROSS_SESSIONS DURABLE_INTENTS FILLS ORACLE NATIVE_ORDERS".split():
    env["RIVALT_V03_" + flag] = "1"
with tempfile.TemporaryDirectory(dir=".local") as tmp:
    try:
        subprocess.run(
            ["bash", "-c", script, "local"], env={**env, "TEMP_BANK": tmp}, check=True
        )
    finally:
        log = Path(tmp) / "ledger/validator.log"
        if log.is_file() and run.is_dir():
            (run / "validator.log").write_bytes(log.read_bytes())
assert (run / "fills/gpr16.json").is_file()
