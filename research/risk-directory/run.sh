#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export DIR_MODE="$1" RIVALT_RPC_PORT="$2" RIVALT_RUN_DIR="$3"
case "$DIR_MODE" in sdk|radix) bin=radix;; sorted|tree) bin="$DIR_MODE";; *) exit 2;; esac
export RIVALT_V03_ELF="$PWD/.local/dir/$bin/rivalt_v03_clearing.so"
unset RIVALT_V03_NATIVE_ORDERS RIVALT_V03_NATIVE_FUNDING
export RIVALT_UNIFIED=1 RIVALT_CLEARING_SCHEMA=7 RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1
export RIVALT_V03_COHORT_PAGES=1 RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1
export DIR_ROOT="$PWD"
bash .local/dir/bank.sh
