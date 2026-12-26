#!/usr/bin/env bash
# Fork a finished schema-6 local funding run with that bank's dumped programs.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
src=${1:?source bank}
export RIVALT_RUN_DIR=${2:?new output directory}
[[ "$src" == .local/* && "$src" != *..* && "$RIVALT_RUN_DIR" == .local/* && "$RIVALT_RUN_DIR" != *..* ]]
mkdir "$RIVALT_RUN_DIR"
mkdir "$RIVALT_RUN_DIR/funding"
cp "$src"/funding/{pending,summary}.json "$RIVALT_RUN_DIR/funding/"
export RIVALT_V03_ELF="$src/clearing.so" RIVALT_V03_ORACLE_ELF="$src/timed-oracle.so"
export RIVALT_MAKER_A_ELF="$src/maker-a.so" RIVALT_MAKER_B_ELF="$src/maker-b.so"
export RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_CLEARING_SCHEMA=6
# v03-profile.ts selects its codecs from this flag before looking at durable orders.
export RIVALT_UNIFIED=0 RIVALT_VENUE_OUTAGE=1
node --import tsx tests/rpc-contract/v03-funding-hourly.ts
