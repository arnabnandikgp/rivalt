#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
base=ca98156ef43e798de4cf9cbd53ca49efd36d1888
d=research/risk-directory
out=.local/dir
src="$out/src"
[[ -d tests/rpc-contract/node_modules && ! -e "$src" ]]
git diff --quiet "$base" -- Cargo.toml Cargo.lock programs crates packages ops tests
mkdir -p "$src"
git archive "$base" Cargo.toml Cargo.lock rust-toolchain.toml programs crates tests/fixtures tests/rpc-contract | tar -xf - -C "$src"
patch -s -d "$src" -p1 < "$d/clearing.patch"
mkdir -p "$src/programs/clearing/src/ticks"
cp "$d/packed.rs" "$src/programs/clearing/src/ticks/"
cp "$d/workload.ts" "$src/tests/rpc-contract/dir-run.ts"
ln -s "$PWD/packages" "$src/packages"
ln -s "$PWD/node_modules" "$src/node_modules"
ln -s "$PWD/tests/rpc-contract/node_modules" "$src/tests/rpc-contract/node_modules"
echo '{"extends":"../../tsconfig.json","include":["src/tests/rpc-contract/dir-run.ts"]}' > "$out/tsconfig.json"
# Pinned harness through the loop that dumps and compares the installed program.
sed -n '1,60p' ops/v03-native-pages.sh | sed 's|^cd .*|cd "$DIR_ROOT"|' > "$out/bank.sh"
echo 'node --import tsx .local/dir/src/tests/rpc-contract/dir-run.ts' >> "$out/bank.sh"
bash -n "$out/bank.sh"
