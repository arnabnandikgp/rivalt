"""One fresh loopback validator per run. Keep signed evidence, discard only the temporary ledger."""

import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

os.chdir(Path(__file__).resolve().parents[2])
name, port = sys.argv[1:]
assert re.fullmatch("[a-z0-9_-]+", name) and 1024 < int(port) < 65000
run = Path(".local") / name
run.parent.mkdir(exist_ok=True)
assert not run.exists()
image = Path("target/control").resolve()
subprocess.run(["shasum", "-a", "256", "-c", "artifacts.sha256"], cwd=image, check=True)
script = Path("ops/v03-native-pages.sh").read_text()
assert script.count("$RIVALT_RUN_DIR/ledger") == 2
script = script.replace('cd "$(dirname "$0")/.."', 'cd "$PWD"').replace(
    "$RIVALT_RUN_DIR/ledger", "$TEMP_BANK/ledger"
)
script = script.replace('if [[ -n "${RIVALT_GPR3:-}" ]]; then exit 0; fi', "exit 0")
journal = Path("target/gpr17").resolve()
subprocess.run(
    ["shasum", "-a", "256", "-c", "artifacts.sha256"], cwd=journal, check=True
)
script = script.replace(
    "program_args=()",
    """export GPR17_ID="$(solana-keygen pubkey target/gpr17/gpr17_bank-keypair.json)"
program_args=(--upgradeable-program target/gpr17/gpr17_bank-keypair.json target/gpr17/gpr17_bank.so .local/keys/payer.json)""",
)
script = script.replace(
    "for step in custody",
    """solana program dump "$GPR17_ID" "$RIVALT_RUN_DIR/journal.so" --url "$RIVALT_RPC_URL"
  cmp target/gpr17/gpr17_bank.so "$RIVALT_RUN_DIR/journal.so"
  for step in custody""",
)
env = dict(
    os.environ,
    RIVALT_CLEARING_SCHEMA="7",
    RIVALT_UNIFIED="1",
    RIVALT_GPR17_CROSS="1",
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
assert (run / "fills/cross17.json").is_file()
