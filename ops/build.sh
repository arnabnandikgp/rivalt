#!/usr/bin/env bash
# Build the gated default binary and the schema-6 local qualification binaries.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
build() {
  local manifest="$1" profile="$2"
  shift 2
  cargo build-sbf --manifest-path "$manifest" --tools-version v1.52 --arch v0 \
    --sbf-out-dir "$PWD/.local/v03/$profile" "$@" -- --locked
}
build programs/clearing/Cargo.toml default
build programs/clearing/Cargo.toml orders --features local-durable-intents
build programs/maker/Cargo.toml maker-default
build programs/maker/Cargo.toml maker-a --features local-pricing
build programs/maker/Cargo.toml maker-b --features local-pricing,maker-b
build tests/fixtures/test-oracle/Cargo.toml oracle --features local-marks
