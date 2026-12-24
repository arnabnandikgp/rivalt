#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
native_case() { python3 -B research/gpr15/local.py 15 "$@"; }
case "${1:?select one suite}" in
  scale) GPR15_WORKERS=2 native_case normal normal15 35500 500-500 1500-1500 5000-5000 10000-10000 25000-25000 ;;
  history) native_case stair stair15 35400 500-0 ;;
  variable) GPR15_WORKERS=2 native_case live price15 35700 500-0 10000-10000 ;;
  interaction) native_case route trade15 35800 500-500 ;;
  concurrent) GPR15_KEEPERS=4 native_case workers team15 35900 10000-10000 ;;
  control) GPR15_KEEPERS=4 native_case serial shared15 36000 10000-10000 ;;
  activity) native_case active busy15 36100 10000-10000 ;;
  early) native_case early quick15 36200 10000-10000 ;;
  widths) for unit in 0 2 4 5 10; do
    GPR15_GROUPS=$unit native_case route "width$unit" "$((36400+100*unit))" 500-500
  done ;;
  keepers) for w in 1 2 8; do
    GPR15_KEEPERS=$w native_case workers "team$w" "$((37600+100*w))" 10000-10000
  done ;;
  rolling) native_case rolling roll15 38900 500-500 ;;
  rebound) GPR15_REBOUND=1 native_case workers rebound15 39000 10000-10000 ;;
  sweep) GPR15_EXTENDED=1 GPR15_WORKERS=2 native_case live sweep15 39100 10000-10000 25000-25000 ;;
  orders) GPR15_ORDERS=1 native_case rolling orders15 39200 500-500 ;;
  *) exit 1 ;;
esac
