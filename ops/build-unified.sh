#!/usr/bin/env bash
# Build the integrated schema-7 local profile for the default-feature Agave 4.2.2 loader.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
version=v1.54
tool_dir=${RIVALT_PLATFORM_TOOLS:-"$HOME/.cache/solana/$version/platform-tools"}
[[ -x "$tool_dir/rust/bin/rustc" && -x "$tool_dir/rust/bin/cargo" ]] || {
  echo "Install the official Anza platform-tools $version in $tool_dir before building." >&2; exit 2;
}
export CARGO_INCREMENTAL=0
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$PWD/target/unified-sbf"}
export RUSTC="$tool_dir/rust/bin/rustc" PATH="$tool_dir/rust/bin:$PATH"
out=${RIVALT_UNIFIED_OUT:-"$PWD/target/unified-deploy"}
mkdir -p "$out"
out=$(cd "$out" && pwd)
build() {
  local path="$1" features="$2" role="$3"
  cargo build-sbf --manifest-path "$path/Cargo.toml" --tools-version "$version" --arch v3 \
    --no-rustup-override --skip-tools-install --sbf-out-dir "$out" --features "$features" -- --locked \
    2>&1 | tee "$out/$role.build.log"
  if rg -qi 'stack offset .* exceeded|max.*stack frame.*exceeded|stack frame of .* bytes.*exceed' "$out/$role.build.log"; then
    echo "SBF stack qualification failed for $role" >&2; exit 1
  fi
}
build programs/clearing local-unified clearing
build programs/maker local-pricing maker-a
cp "$out/rivalt_v03_maker.so" "$out/maker-a.so"
build programs/maker local-pricing,maker-b maker-b
cp "$out/rivalt_v03_maker.so" "$out/maker-b.so"
build tests/fixtures/test-oracle local-marks oracle
(cd "$out" && shasum -a 256 rivalt_v03_clearing.so maker-{a,b}.so rivalt_v03_test_oracle.so > artifacts.sha256)
