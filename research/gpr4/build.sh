#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
case "${1:-}" in
  pilot|band) ;;
  *) echo "Expected pilot or band" >&2; exit 2 ;;
esac
dir="$PWD/target/gpr4-$1"
mkdir -p "$dir"
export CARGO_INCREMENTAL=0
build() {
  cargo build-sbf --manifest-path "$1/Cargo.toml" --tools-version v1.52 --arch v0 \
    --sbf-out-dir "$dir" --features "$2" -- --locked 2>&1 | tee "$dir/$3.log"
  if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' "$dir/$3.log"; then exit 1; fi
}
if [[ "$1" = band ]]; then python3 research/gpr4/band.py; else python3 research/gpr4/assemble.py; fi
export CARGO_TARGET_DIR="$PWD/target"
build target/gpr-bank/programs/clearing local-unified clearing
build programs/maker local-pricing maker-a
cp "$dir/rivalt_v03_maker.so" "$dir/maker-a.so"
build programs/maker local-pricing,maker-b maker-b
cp "$dir/rivalt_v03_maker.so" "$dir/maker-b.so"
build tests/fixtures/test-oracle local-marks oracle
(cd "$dir" && shasum -a 256 rivalt_v03_clearing.so maker-{a,b}.so rivalt_v03_test_oracle.so > artifacts.sha256)
