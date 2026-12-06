#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
export RIVALT_V03_NATIVE_ORDERS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_CROSS_SESSIONS=1
export RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_EXACT_LANE=1
export RIVALT_MAKER_A_ELF=.local/v03/maker-a/rivalt_v03_maker.so
export RIVALT_MAKER_B_ELF=.local/v03/maker-b/rivalt_v03_maker.so
export RIVALT_V03_ORACLE_ELF=.local/v03/oracle/rivalt_v03_test_oracle.so
case "$1" in
control) export RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so ;;
research)
    export RIVALT_V03_ELF=.local/r025/build/rivalt_v03_clearing.so
    export R02_STATEFUL=1
    ;;
*) exit 2 ;;
esac
: "${RIVALT_AGAVE_VALIDATOR:?set the instrumented validator path}"
: "${RIVALT_RUN_DIR:?set a fresh .local/... path}"
mkdir -p .local/r025
# Genesis-preloaded producer at a deterministic public key. No deployment claim.
if [[ "$1" == research ]]; then
    export R02_LIVE_PROGRAM=737HkCfVjz7GrvKg7WjnSBYSVmeKaW1qGsUZB8VMe1M8
    python3 - <<'PY'
from pathlib import Path
s=Path("ops/v03-native-pages.sh").read_text().replace('cd "$(dirname "$0")/.."','cd "$PWD"')
needle='program_args=()'
assert s.count(needle)==1
s=s.replace(needle,'program_args=(--upgradeable-program "$R02_LIVE_PROGRAM" .local/r024/canonical/r02_quote_probe.so .local/keys/payer.json)')
marker='python3 -B tests/performance/v03-page-scheduling.py "$RIVALT_RUN_DIR"'
assert s.count(marker)==1
s=s.replace(marker, 'if [[ "${R02_OVERLAP:-0}" == 1 ]]; then test -s "$RIVALT_RUN_DIR/fills/partial/results.json"; else '+marker+'; fi')
Path(".local/r025/validator.sh").write_text(s)
PY
    exec bash .local/r025/validator.sh
fi
exec bash ops/v03-native-pages.sh
