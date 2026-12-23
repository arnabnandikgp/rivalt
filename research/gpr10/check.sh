#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
bash research/gpr9/check.sh
lib="$PWD/target/controls/debug"
rustc --edition 2021 research/gpr10/control.rs -L dependency="$lib/deps" \
  --extern "rivalt_v03_core=$lib/librivalt_v03_core.rlib" -o "$lib/gpr10-control"
python3 -B research/gpr10/compare.py
