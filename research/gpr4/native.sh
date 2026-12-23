#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export RIVALT_GPR3=pilot RIVALT_GPR_N="${2:?sources}" RIVALT_GPR4="${5:?mark}"
export RIVALT_RUN_DIR=".local/${3:?new run name}" RIVALT_RPC_PORT="${4:?port}"
[[ "$3" =~ ^[a-zA-Z0-9_-]+$ && "$2" =~ ^[0-9]+$ && $2 -ge 6 && $(( $2 % 6 )) == 0 ]]
case "$1:$5" in
  pilot:89|pilot:91|band:88) ;;
  *) exit 2 ;;
esac
export RIVALT_GPR_JOINT=0 RIVALT_GPR_COHORT=0 RIVALT_GPR_SECOND=0 RIVALT_GPR_MUTATE=0
: "${RIVALT_AGAVE_VALIDATOR:?set the path to the instrumented local validator}"
export RIVALT_AGAVE_VALIDATOR
bin="$PWD/target/gpr4-$1"
export RIVALT_V03_ELF="$bin/rivalt_v03_clearing.so" RIVALT_MAKER_A_ELF="$bin/maker-a.so" RIVALT_MAKER_B_ELF="$bin/maker-b.so" RIVALT_V03_ORACLE_ELF="$bin/rivalt_v03_test_oracle.so"
export RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1 RIVALT_V03_NATIVE_ORDERS=1
(cd "$bin" && shasum -a 256 -c artifacts.sha256)
bash ops/v03-native-pages.sh
test -s "$RIVALT_RUN_DIR/fills/gpr3.json"
