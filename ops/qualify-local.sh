#!/usr/bin/env bash
# Exercise the deployed durable-orders profile and its finalized database projection.
set -euo pipefail
cd "$(dirname "$0")/.."
export RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so
if [[ ${RIVALT_GPR_QUALIFY:-0} == 1 ]]; then
  export RIVALT_V03_ELF=.local/gpr-elf/rivalt_v03_clearing.so
  if [[ ${RIVALT_GPR_NORMAL:-} == release ]]; then
    export RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so
  elif [[ ${RIVALT_GPR_MARK_PAIR:-0} == 1 ]]; then
    export RIVALT_V03_ELF=.local/gpr-mark-elf/rivalt_v03_clearing.so
    if [[ ${RIVALT_GPR_PREVIEW:-0} == 1 ]]; then
      export RIVALT_V03_ELF=.local/gpr-preview-elf/rivalt_v03_clearing.so
    elif [[ ${RIVALT_GPR_PROFIT_COMPARATOR:-0} == 1 ]]; then
      export RIVALT_V03_ELF=.local/gpr-profit-elf/rivalt_v03_clearing.so
    fi
  elif [[ ${RIVALT_GPR_BUDGET:-0} == 1 ]]; then
    export RIVALT_V03_ELF=.local/gpr-budget-elf/rivalt_v03_clearing.so
  elif [[ ${RIVALT_GPR_CENSUS:-0} == 1 ]]; then
    export RIVALT_V03_ELF=.local/gpr-census-elf/rivalt_v03_clearing.so
  fi
fi
export RIVALT_V03_ORACLE_ELF=.local/v03/oracle/rivalt_v03_test_oracle.so
export RIVALT_MAKER_A_ELF=.local/v03/maker-a/rivalt_v03_maker.so
export RIVALT_MAKER_B_ELF=.local/v03/maker-b/rivalt_v03_maker.so
export RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1
export RIVALT_V03_ORACLE=1 RIVALT_V03_RESERVES=1 RIVALT_V03_FILLS=1
exec bash ops/v03-custody-smoke.sh
