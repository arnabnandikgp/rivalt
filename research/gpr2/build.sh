#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
cd research/gpr2
export CARGO_INCREMENTAL=0
mkdir -p target
cargo build-sbf --arch v0 --tools-version v1.52 --features bank -- --locked --lib 2>&1 | tee target/build.log
if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' target/build.log; then exit 1; fi
shasum -a 256 target/deploy/rivalt_gpr2_lab.so
