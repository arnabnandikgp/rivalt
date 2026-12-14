#!/usr/bin/env bash
# Build locally with Solana platform-tools v1.54. Refuse SBF stack overflow diagnostics.
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${RIVALT_PLATFORM_TOOLS:?path to v1.54 platform-tools}"
export CARGO_TARGET_DIR="$PWD/.local/ol/build" CARGO_INCREMENTAL=0
export RUSTC="$RIVALT_PLATFORM_TOOLS/rust/bin/rustc" PATH="$RIVALT_PLATFORM_TOOLS/rust/bin:$PATH"
command -v rg >/dev/null || { echo "ripgrep is required to check SBF stack diagnostics" >&2; exit 1; }
mkdir -p .local/ol/bin
compile() {
    local manifest=$1 binary=$2 output=$3
    local log=".local/ol/$output-build.log"
    cargo build --locked --manifest-path "$manifest" --target sbpfv3-solana-solana --release > "$log" 2>&1 || { tail -60 "$log"; return 1; }
    if rg -i 'stack offset .* exceeded|stack frame .*exceed|overflows the maximum allowed frame space' "$log"; then
        return 1
    else
        local status=$?
        if [[ $status != 1 ]]; then return "$status"; fi
    fi
    "$RIVALT_PLATFORM_TOOLS/llvm/bin/llvm-objcopy" --strip-all "$CARGO_TARGET_DIR/sbpfv3-solana-solana/release/$binary.so" ".local/ol/bin/$output.so"
}
compile tests/fixtures/trader-controller/Cargo.toml rivalt_test_trader_controller trader-controller
compile examples/open-liquidity/liquidity-vault/Cargo.toml rivalt_liquidity_vault_example liquidity-vault
compile examples/open-liquidity/trading-vault/Cargo.toml rivalt_trading_vault_example trading-vault
shasum -a 256 .local/ol/bin/*.so
