#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
mkdir -p target/gpr13
export CARGO_TARGET_DIR="$PWD/target/gpr13/build"
cargo build-sbf --manifest-path research/gpr13/bank/Cargo.toml --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/target/gpr13" -- --locked 2>&1 | tee target/gpr13/build.log
if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' target/gpr13/build.log; then exit 1; fi
(cd target/gpr13 && shasum -a 256 gpr13_bank.so >artifacts.sha256)
