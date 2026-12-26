#!/usr/bin/env bash
# Local fixture only. This binary has a different remaining-account contract.
set -euo pipefail
: "${RIVALT_PLATFORM_TOOLS:?set to the v1.54 platform tools directory}"
export CARGO_INCREMENTAL=0 CARGO_TARGET_DIR="$PWD/target/recovery-sbf"
export RUSTC="$RIVALT_PLATFORM_TOOLS/rust/bin/rustc"
export PATH="$RIVALT_PLATFORM_TOOLS/rust/bin:$PATH"
mkdir -p .local
profile=local-recovery-shadow
output=.local/recovery-shadow.so
if [[ "${1:-}" == "--payments" ]]; then
    profile=local-recovery
    output=.local/recovery.so
elif [[ "${1:-}" == "--unified" ]]; then
    profile=local-unified
    output=.local/unified.so
elif (( $# )); then
    echo 'Expected no arguments, --payments or --unified' >&2
    exit 2
fi
cargo build --locked --offline --release --target sbpfv3-solana-solana \
    -p rivalt-v03-clearing --features "$profile" 2>&1 | tee .local/recovery-shadow.log
if grep -Ei 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' .local/recovery-shadow.log; then
  echo "Stack qualification failed" >&2
  exit 1
fi
"$RIVALT_PLATFORM_TOOLS/llvm/bin/llvm-objcopy" --strip-all \
    "$CARGO_TARGET_DIR/sbpfv3-solana-solana/release/rivalt_v03_clearing.so" "$output"
shasum -a 256 "$output"
