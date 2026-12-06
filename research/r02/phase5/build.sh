#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
python3 research/r02/phase5/prepare.py
cargo build-sbf --manifest-path .local/r025/source/programs/clearing/Cargo.toml \
  --tools-version v1.52 --arch v0 --features local-durable-intents \
  --sbf-out-dir .local/r025/build -- --locked --offline >.local/r025/build.log 2>&1
if rg '^Error:|Stack offset .* exceeded' .local/r025/build.log; then
  exit 1
fi
shasum -a 256 .local/r025/build/rivalt_v03_clearing.so
