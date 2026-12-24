#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export RIVALT_GPR3=pilot RIVALT_GPR_N="${2:?sources}" RIVALT_GPR7=mixed RIVALT_GPR10=offset RIVALT_GPR11="${1:?scenario}" RIVALT_GPR8=scarce RIVALT_GPR4=88
export RIVALT_RUN_DIR=".local/${3:?fresh run name}" RIVALT_RPC_PORT="${4:?port}"
[[ "$3" =~ ^[a-zA-Z0-9_-]+$ && "$2" =~ ^[0-9]+$ && $2 -ge 12 && $(( $2 % 4 )) == 0 ]]
unset RIVALT_GPR6 RIVALT_GPR5 RIVALT_GPR4_CONTROLS
export RIVALT_GPR_JOINT=0 RIVALT_GPR_COHORT=0 RIVALT_GPR_SECOND=0 RIVALT_GPR_MUTATE=0
unset RIVALT_GPR9
export RIVALT_GPR12="$1"
case "$1" in
  restart) image=gpr10; export RIVALT_GPR11=control ;;
  root|cash|shared|pair|mixed|clean|many) image=gpr12; export RIVALT_GPR11=direct ;;
  *) exit 1 ;;
esac
: "${RIVALT_AGAVE_VALIDATOR:?set the path to the instrumented local validator}"
export RIVALT_AGAVE_VALIDATOR
bin="$PWD/target/$image"
export RIVALT_V03_ELF="$bin/rivalt_v03_clearing.so" RIVALT_MAKER_A_ELF="$bin/maker-a.so" RIVALT_MAKER_B_ELF="$bin/maker-b.so" RIVALT_V03_ORACLE_ELF="$bin/rivalt_v03_test_oracle.so"
export RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1 RIVALT_V03_NATIVE_ORDERS=1
(cd "$bin" && shasum -a 256 -c artifacts.sha256)
if (( $2 >= 5000 )); then
  # Keep the full short-lived bank for historical signature queries.
  # The generated sibling needs the same relative repository root as ops/.
  runner="$(mktemp "$PWD/target/gpr10-native.XXXXXX")"
  trap 'rm -f "$runner"' EXIT
  grep -q -- '--limit-ledger-size 10000 ' ops/v03-native-pages.sh
  sed 's/--limit-ledger-size 10000 /--limit-ledger-size 1000000 /' ops/v03-native-pages.sh >"$runner"
  bash "$runner"
else
  bash ops/v03-native-pages.sh
fi
test -s "$RIVALT_RUN_DIR/fills/gpr3.json"
