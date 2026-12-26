#!/usr/bin/env bash
# Signed schema-6 custody on one fresh loopback bank for the full interval.
set -euo pipefail
cd "$(dirname "$0")/.."
export RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so
export RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1
export RIVALT_ENDURANCE_MINUTES=${RIVALT_ENDURANCE_MINUTES:-1440}
export RIVALT_RUN_DIR=${RIVALT_RUN_DIR:-.local/endurance-$(date -u +%Y%m%dT%H%M%SZ)-$$}
[[ "$RIVALT_RUN_DIR" == .local/* && "$RIVALT_RUN_DIR" != *..* && ! -e "$RIVALT_RUN_DIR" ]]
[[ "$RIVALT_ENDURANCE_MINUTES" =~ ^[1-9][0-9]{0,3}$ ]] && ((RIVALT_ENDURANCE_MINUTES<=1440)) || exit 2
exec bash ops/v03-custody-smoke.sh
