#!/usr/bin/env bash
# Reproduce the host comparisons against committed, compact bank observations.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export CARGO_TARGET_DIR="$PWD/target/controls" CARGO_INCREMENTAL=0
export CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0
bash research/gpr4/controls.sh
lib="$CARGO_TARGET_DIR/debug"
rustc --edition 2021 research/gpr5/control.rs -L dependency="$lib/deps" \
  --extern "rivalt_v03_core=$lib/librivalt_v03_core.rlib" -o "$lib/gpr5-control"
rustc --edition 2021 --test research/gpr5/joint.rs -L dependency="$lib/deps" \
  --extern "rivalt_v03_core=$lib/librivalt_v03_core.rlib" \
  --extern "rivalt_vault_common=$lib/librivalt_vault_common.rlib" -o "$lib/gpr5-joint"
"$lib/gpr5-joint"
python3 -B research/gpr5/verify.py
