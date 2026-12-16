#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../.."
export ORDER_LAYOUT="$1" RIVALT_RPC_PORT="$2" RIVALT_RUN_DIR="$3"
case "$ORDER_LAYOUT" in control|array|sokoban) ;; *) exit 2;; esac
export RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1
export RIVALT_V03_NATIVE_ORDERS=1
export RIVALT_V03_ELF="$PWD/.local/sx/$ORDER_LAYOUT/rivalt_v03_clearing.so"
export RIVALT_MAKER_A_ELF="$PWD/.local/sx/control/maker-a.so" RIVALT_MAKER_B_ELF="$PWD/.local/sx/control/maker-b.so"
export RIVALT_V03_ORACLE_ELF="$PWD/.local/sx/control/rivalt_v03_test_oracle.so"
export RIVALT_ORDER_ROOT="$PWD"
bash .local/sx/bank.sh
