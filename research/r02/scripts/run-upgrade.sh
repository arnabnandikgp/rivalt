#!/usr/bin/env bash
# Fresh private banks with explicit loader policies. All transactions use v1.
set -euo pipefail
cd "$(dirname "$0")/../../.."
mode=${1:-default}
case "$mode" in default|compatible) ;; *) exit 2;; esac
export R02_RUN_DIR="$PWD/.local/r02/upgrade-$mode" R02_REPS=0 R02_LOADER_CHECK="$mode"
mkdir -p "$R02_RUN_DIR"
for profile in gateway canonical contextual; do ln -sfn "../$profile" "$R02_RUN_DIR/$profile"; done
R02_PORT="${R02_PORT:-24521}" bash research/r02/scripts/run-rpc.sh native-agave
