#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
bash research/gpr5/check.sh
lib="$PWD/target/controls/debug"
rustc --edition 2021 research/gpr6/oracle.rs -L dependency="$lib/deps" \
  --extern "rivalt_v03_core=$lib/librivalt_v03_core.rlib" -o "$lib/gpr6-control"
rustc --edition 2021 --test research/gpr6/cross.rs -L dependency="$lib/deps" \
  --extern "rivalt_v03_core=$lib/librivalt_v03_core.rlib" -o "$lib/gpr6-cross"
"$lib/gpr6-cross"
python3 -B research/gpr6/verify.py
