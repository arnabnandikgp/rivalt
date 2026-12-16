#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export CARGO_INCREMENTAL=0 CARGO_TARGET_DIR="$PWD/.local/sx/build"
export RIVALT_UNIFIED_OUT="$PWD/.local/sx/control"
bash ops/build-unified.sh
tool_dir=${RIVALT_PLATFORM_TOOLS:-"$HOME/.cache/solana/v1.54/platform-tools"}
export RUSTC="$tool_dir/rust/bin/rustc" PATH="$tool_dir/rust/bin:$PATH"
for mode in array sokoban; do
  features=local-unified
  if [[ "$mode" = sokoban ]]; then features="$features,sokoban-page"; fi
  out="$PWD/.local/sx/$mode"
  mkdir -p "$out"
  cargo build-sbf --manifest-path .local/sx/src/programs/clearing/Cargo.toml --tools-version v1.54 --arch v3 \
    --no-rustup-override --skip-tools-install --sbf-out-dir "$out" --features "$features" -- --locked \
    2>&1 | tee "$out/build.log"
  if rg -qi 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' "$out/build.log"; then exit 1; fi
  shasum -a 256 "$out/rivalt_v03_clearing.so"
done
