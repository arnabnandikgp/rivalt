#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
bash research/gpr7/check.sh
lib="$PWD/target/controls/debug"
rustc --edition 2021 research/gpr8/cells.rs -L dependency="$lib/deps" \
    --extern "rivalt_v03_core=$lib/librivalt_v03_core.rlib" -o "$lib/gpr8-cells"
python3 -B research/gpr8/compare.py
