#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../../.."
source ops/env.sh
for feature in gateway canonical contextual; do
  cargo build-sbf --manifest-path research/r02/probe/Cargo.toml --features "$feature" --tools-version v1.52 --arch v0 --sbf-out-dir "$PWD/.local/r02/$feature" -- --locked --offline
done
