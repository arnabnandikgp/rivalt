#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
python3 -B research/gpr14/bridge.py
mkdir -p target/gpr14-bridge
export CARGO_TARGET_DIR="$PWD/target/gpr14-bridge/build"
cargo build-sbf --manifest-path target/gpr14-bridge/source/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/target/gpr14-bridge" -- --locked 2>&1 | tee target/gpr14-bridge/build.log
if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' target/gpr14-bridge/build.log; then exit 1; fi
(cd target/gpr14-bridge && shasum -a 256 gpr14_bank.so >artifacts.sha256)
