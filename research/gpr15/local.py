"""Run either disposable validator. Preserve observations, release temporary ledger space."""

import os
import re
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import sys

root = Path(__file__).resolve().parents[2]
os.chdir(root)
which, mode, run, port, *cases = sys.argv[1:]
assert which in ("14", "15") and re.fullmatch("[a-z0-9_-]+", run)
assert cases and all(re.fullmatch("[0-9]+-[0-9]+", c) for c in cases)
assert 1024 < int(port) < 65440
out = Path(".local") / run
assert not out.exists()
out.parent.mkdir(exist_ok=True)
src = (
    Path("research/gpr14/native.sh")
    .read_text()
    .replace('cd "$(dirname "$0")/../.."', 'cd "$PWD"')
)
src = src.replace('"$dir/ledger"', '"$TEMP_BANK/ledger"').replace(
    '"$dir/ledger/validator.log"', '"$TEMP_BANK/ledger/validator.log"'
)
if which == "15":
    src = (
        src.replace("gpr14", "gpr15")
        .replace("GPR14", "GPR15")
        .replace(
            'if [[ "${GPR15_MODE:-normal}" == bridge ]]; then artifacts=target/gpr15-bridge; fi',
            "",
        )
    )
with TemporaryDirectory(dir=".local") as tmp:
    env = {**os.environ, "TEMP_BANK": tmp, "GPR" + which + "_MODE": mode}
    try:
        subprocess.run(
            ["bash", "-c", src, "local", run, port, *cases], env=env, check=True
        )
    finally:
        log = Path(tmp) / "ledger" / "validator.log"
        if log.exists() and out.is_dir():
            (out / "validator.log").write_bytes(log.read_bytes())
