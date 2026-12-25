#!/usr/bin/env bash
# Fresh signed loopback fixture, run at repository root.
set -euo pipefail
source ops/env.sh
tag=${1:?choose a fresh tag}
run=${2:?choose a fresh run name}
[[ "$tag" =~ ^[a-zA-Z0-9]+$ && "$run" =~ ^[a-zA-Z0-9]+$ ]]
: "${RIVALT_AGAVE_VALIDATOR:?instrumented Agave 4.2.2}"
: "${RIVALT_UNIFIED_OUT:?pinned maker and oracle binaries}"
export RIVALT_MAKER_A_ELF="$RIVALT_UNIFIED_OUT/maker-a.so"
export RIVALT_MAKER_B_ELF="$RIVALT_UNIFIED_OUT/maker-b.so"
export RIVALT_V03_ORACLE_ELF="$RIVALT_UNIFIED_OUT/rivalt_v03_test_oracle.so"
# Always pair the archived checkout with its own build, even after release setup.
export RIVALT_V03_ELF="$PWD/.local/r05-$tag.so"
test -s "$RIVALT_V03_ELF"
export RIVALT_RUN_DIR=".local/$run" RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1
export RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_CROSS_SESSIONS=1
export RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1
export RIVALT_PACKED_ADL=1 RIVALT_V03_NATIVE_ORDERS=1
for f in "$RIVALT_MAKER_A_ELF" "$RIVALT_MAKER_B_ELF" "$RIVALT_V03_ORACLE_ELF"; do
  hash=$(shasum -a 256 "$f" | cut -d' ' -f1)
  grep -Fqx "$hash  $(basename "$f")" docs/verification/unified/artifacts.sha256
done
fixture=bank; if [[ "${R05_RESCUE:-0}" == 1 ]]; then fixture=rescue; fi
cp "research/r05/$fixture.ts" ".local/r05-$tag/tests/rpc-contract/r05.ts"
cd ".local/r05-$tag"
R05_ARM=$(cat .arm)
export R05_ARM
# Reuse only the native bank bootstrap. R05 returns before the packed-order workload.
bash ops/v03-native-pages.sh
test -s "$RIVALT_RUN_DIR/fills/r05.json"
