#!/usr/bin/env bash
# Host-side checks for the two reference applications.
set -euo pipefail
cd "$(dirname "$0")/../.."
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/.local/ol/host}"
cargo test --locked --manifest-path examples/open-liquidity/trading-vault/Cargo.toml
cargo test --locked --manifest-path examples/open-liquidity/liquidity-vault/Cargo.toml
cargo build --locked --manifest-path examples/open-liquidity/vault-common/Cargo.toml --example compare
python3 tests/reference/open-liquidity/compare.py "$CARGO_TARGET_DIR/debug/examples/compare"
python3 tests/reference/open-liquidity/interleaved.py "$CARGO_TARGET_DIR/debug/examples/compare"
