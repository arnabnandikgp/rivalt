#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
mkdir -p target/gpr14
export CARGO_TARGET_DIR="$PWD/target/gpr14/build"
cargo build-sbf --manifest-path research/gpr14/bank/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/target/gpr14" -- --locked 2>&1 | tee target/gpr14/build.log
if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' target/gpr14/build.log; then exit 1; fi
(cd target/gpr14 && shasum -a 256 gpr14_bank.so >artifacts.sha256)
