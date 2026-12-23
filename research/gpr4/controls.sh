#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export CARGO_TARGET_DIR="$PWD/target/controls"
cargo build --locked --manifest-path examples/open-liquidity/vault-common/Cargo.toml
cargo build --locked -p rivalt-v03-core --features unified
lib="$CARGO_TARGET_DIR/debug"
rustc --edition 2021 --test research/gpr4/controls.rs -L dependency="$lib/deps" \
 --extern "rivalt_v03_core=$lib/librivalt_v03_core.rlib" \
 --extern "rivalt_vault_common=$lib/librivalt_vault_common.rlib" -o "$lib/gpr-controls"
"$lib/gpr-controls"
