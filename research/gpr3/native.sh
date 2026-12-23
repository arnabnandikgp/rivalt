#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export RIVALT_GPR3="${1:?control or pilot}" RIVALT_GPR_N="${2:-6}"
export RIVALT_RUN_DIR=".local/${3:?new run name}"
export RIVALT_GPR_JOINT="${5:-0}"
export RIVALT_GPR_COHORT="${6:-0}"
export RIVALT_GPR_SECOND="${7:-0}"
export RIVALT_GPR_MUTATE="${8:-0}"
export RIVALT_RPC_PORT="${4:-21241}"
case "$RIVALT_GPR3" in
  control|pilot) ;;
  *) echo "Expected control or pilot" >&2; exit 2 ;;
esac
[[ "$3" =~ ^[a-zA-Z0-9_-]+$ && "$RIVALT_GPR_N" =~ ^[0-9]+$ ]]
for mode in "$RIVALT_GPR_JOINT" "$RIVALT_GPR_COHORT" "$RIVALT_GPR_SECOND" "$RIVALT_GPR_MUTATE"; do
  [[ "$mode" == 0 || "$mode" == 1 ]]
done
variants=$((RIVALT_GPR_JOINT + RIVALT_GPR_COHORT + RIVALT_GPR_SECOND + RIVALT_GPR_MUTATE))
[[ "$variants" == 0 || ( "$variants" == 1 && "$RIVALT_GPR3" == pilot ) ]]
: "${RIVALT_AGAVE_VALIDATOR:?set the path to the instrumented local validator}"
export RIVALT_AGAVE_VALIDATOR
bin="$PWD/target/$RIVALT_GPR3"
export RIVALT_V03_ELF="$bin/rivalt_v03_clearing.so" RIVALT_MAKER_A_ELF="$bin/maker-a.so" RIVALT_MAKER_B_ELF="$bin/maker-b.so" RIVALT_V03_ORACLE_ELF="$bin/rivalt_v03_test_oracle.so"
export RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1 RIVALT_V03_NATIVE_ORDERS=1
(cd "$bin" && shasum -a 256 -c artifacts.sha256)
bash ops/v03-native-pages.sh
test -s "$RIVALT_RUN_DIR/fills/gpr3.json"
