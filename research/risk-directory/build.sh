#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
tool_dir=${RIVALT_PLATFORM_TOOLS:-"$HOME/.cache/solana/v1.54/platform-tools"}
export CARGO_INCREMENTAL=0 CARGO_TARGET_DIR="$PWD/.local/dir/build"
export RUSTC="$tool_dir/rust/bin/rustc" PATH="$tool_dir/rust/bin:$PATH"
for mode in radix sorted tree; do
  features=local-unified
  prefix=.local/dir/src/
  if [[ "$mode" = radix ]]; then prefix=""; fi
  if [[ "$mode" = tree ]]; then features="$features,directory-tree"; fi
  out="$PWD/.local/dir/$mode"
  mkdir -p "$out"
  cargo build-sbf --manifest-path "${prefix}programs/clearing/Cargo.toml" --tools-version v1.54 --arch v3 \
    --no-rustup-override --skip-tools-install --sbf-out-dir "$out" --features "$features" -- --locked \
    2>&1 | tee "$out/build.log"
  if rg -qi 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' "$out/build.log"; then exit 1; fi
  shasum -a 256 "$out/rivalt_v03_clearing.so"
done
