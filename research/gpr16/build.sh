#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
# The ordinary image is the comparison and supplies both makers and the oracle.
if [[ "${1:-}" != --reuse-control ]]; then bash research/gpr3/build.sh control; fi
export CARGO_TARGET_DIR="$PWD/target" CARGO_INCREMENTAL=0
dir="$PWD/target/gpr16"
mkdir -p "$dir"
python3 -B research/gpr16/assemble.py
cargo build-sbf --manifest-path target/gpr16-bank/programs/clearing/Cargo.toml --tools-version v1.52 --arch v0 \
  --sbf-out-dir "$dir" --features local-unified -- --locked 2>&1 | tee "$dir/clearing.log"
if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' "$dir/clearing.log"; then exit 1; fi
cp target/control/{maker-a,maker-b,rivalt_v03_test_oracle}.so "$dir/"
(cd "$dir" && shasum -a 256 rivalt_v03_clearing.so maker-{a,b}.so rivalt_v03_test_oracle.so > artifacts.sha256)
