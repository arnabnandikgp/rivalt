#!/usr/bin/env bash
# Use the same direct v1.54 path for both banks (docs/verification/maker-capital.md).
set -euo pipefail
tag=${1:?fresh checkout tag from prepare.py}
[[ "$tag" =~ ^[a-zA-Z0-9]+$ ]]
: "${RIVALT_PLATFORM_TOOLS:?Anza v1.54 platform tools directory}"
lab="$PWD/.local/r04-$tag"
test -f "$lab/.arm"
export CARGO_INCREMENTAL=0 CARGO_TARGET_DIR="$PWD/target/r04-sbf"
export RUSTC="$RIVALT_PLATFORM_TOOLS/rust/bin/rustc"
export PATH="$RIVALT_PLATFORM_TOOLS/rust/bin:$PATH"
cargo build --locked --offline --release --target sbpfv3-solana-solana \
    --manifest-path "$lab/programs/clearing/Cargo.toml" --features local-unified 2>&1 | tee "$lab.build.log"
if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' "$lab.build.log"; then
  echo "Stack qualification failed" >&2
  exit 1
fi
"$RIVALT_PLATFORM_TOOLS/llvm/bin/llvm-objcopy" --strip-all \
    "$CARGO_TARGET_DIR/sbpfv3-solana-solana/release/rivalt_v03_clearing.so" "$lab.so"
shasum -a 256 "$lab.so"
