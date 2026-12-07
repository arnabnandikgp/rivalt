#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
tools=${RIVALT_PLATFORM_TOOLS:-"$PWD/.local/pl/v1.54/platform-tools"}
export CARGO_TARGET_DIR="$PWD/.local/pl/build" CARGO_INCREMENTAL=0
export PATH="$tools/rust/bin:$PATH" RUSTC="$tools/rust/bin/rustc"
out=.local/pl/sbf-out
mkdir -p "$out"
for role in controller oracle-publisher lp-program clearing; do
    if [[ "$role" == controller ]]; then
        path=research/open-liquidity/controller
        name=pl_sponsor_controller
        flags=()
    elif [[ "$role" == oracle-publisher ]]; then
        path=research/open-liquidity/oracle-publisher
        name=pl_oracle_publisher
        flags=()
    elif [[ "$role" == lp-program ]]; then
        path=research/open-liquidity/lp-program
        name=pl_lp_pool
        flags=()
    else
        path=programs/clearing
        name=rivalt_v03_clearing
        flags=(--features research-owner-unwind)
    fi
    cargo build --manifest-path "$path/Cargo.toml" --target sbpfv3-solana-solana \
        --locked --offline --release "${flags[@]}" > ".local/pl/$role-build.log" 2>&1
    if rg -qi 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed|overflows the maximum allowed frame space' ".local/pl/$role-build.log"; then exit 1; fi
    "$tools/llvm/bin/llvm-objcopy" --strip-all "$CARGO_TARGET_DIR/sbpfv3-solana-solana/release/$name.so" "$out/$role.so"
done
shasum -a 256 "$out"/*.so
