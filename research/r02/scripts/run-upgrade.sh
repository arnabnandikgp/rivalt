#!/usr/bin/env bash
# The native deployment verifier accepts new SBF v3 bytecode on this fixture bank.
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
root="$PWD/.local/r02"
cargo build-sbf --manifest-path research/r02/probe/Cargo.toml --features contextual --tools-version v1.52 \
  --arch v3 --sbf-out-dir "$root/upgrade-image-v3" -- --locked -Zbuild-std=std,panic_abort
mkdir -p "$root/upgrade"
for profile in gateway canonical contextual; do ln -sfn "../$profile" "$root/upgrade/$profile"; done
export R02_UPGRADE_ELF="$root/upgrade-image-v3/r02_quote_probe.so"
export R02_RUN_DIR="$root/upgrade" R02_REPS=0 R02_LOADER_CHECK=1
R02_PORT="${R02_PORT:-24521}" bash research/r02/scripts/run-rpc.sh native-agave
