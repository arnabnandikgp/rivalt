"""Run the existing signed order and instrumented scheduler fixtures on a fresh local bank."""
from pathlib import Path
import os
import subprocess
import sys

root = Path(__file__).resolve().parents[2]
os.chdir(root)
profile, run, port = sys.argv[1:]
if profile not in {"candidate", "control"}:
    raise ValueError(profile)
env = dict(os.environ, R03_BENCH="1", R02_STATEFUL="1", R02_EXITS="1",
           RIVALT_V03_NATIVE_ORDERS="1", RIVALT_V03_DURABLE_INTENTS="1", RIVALT_V03_CROSS_SESSIONS="1",
           RIVALT_V03_COHORT_PAGES="1", RIVALT_V03_EXACT_LANE="1", RIVALT_RUN_DIR=run,
           RIVALT_RPC_PORT=port, R02_LIVE_PROGRAM="737HkCfVjz7GrvKg7WjnSBYSVmeKaW1qGsUZB8VMe1M8",
           RIVALT_MAKER_A_ELF=".local/v03/maker-a/rivalt_v03_maker.so",
           RIVALT_MAKER_B_ELF=".local/v03/maker-b/rivalt_v03_maker.so",
           RIVALT_V03_ORACLE_ELF=".local/v03/oracle/rivalt_v03_test_oracle.so")
env.pop("R03_LOCAL",None)
if profile == "candidate":
    env.update(R03_LOCAL="1", RIVALT_V03_ELF=".local/r03/elf/rivalt_v03_clearing.so")
else:
    env["RIVALT_V03_ELF"] = os.environ["R03_CONTROL_ELF"]
driver = (root / "ops/v03-native-pages.sh").read_text()
driver = driver.replace('cd "$(dirname "$0")/.."','cd "$PWD"')
driver = driver.replace('program_args=()', 'program_args=(--upgradeable-program "$R02_LIVE_PROGRAM" .local/r024/canonical/r02_quote_probe.so .local/keys/payer.json)')
# The inherited page report has assertions specific to the control's common writers.
driver = driver.replace('python3 -B tests/performance/v03-page-scheduling.py "$RIVALT_RUN_DIR"',
                        'test -s "$RIVALT_RUN_DIR/fills/native/results.json"')
out = root / ".local/r03/validator.sh"
out.write_text(driver)
subprocess.run(["bash", str(out)],env=env,check=True)
