#!/usr/bin/env bash
# Build disposable sources next to the pinned checkout. No edits to workspace programs or SDK.
set -euo pipefail
cd "$(dirname "$0")/../.."
base=ca98156ef43e798de4cf9cbd53ca49efd36d1888
here="$PWD/research/durable-orders"
dst="${1:-.local/sx}"
[[ "$dst" == .local/* && ! -e "$dst/src" && -d tests/rpc-contract/node_modules ]]
git diff --quiet "$base" -- Cargo.toml Cargo.lock programs crates packages ops tests
mkdir -p "$dst/src"
git archive "$base" Cargo.toml Cargo.lock programs crates rust-toolchain.toml tests/fixtures tests/rpc-contract | tar -xf - -C "$dst/src"
cp "$dst/src/tests/rpc-contract/v03-fills-rpc.ts" "$dst/src/tests/rpc-contract/sx-driver.ts"
patch -s -d "$dst/src" -p1 < "$here/clearing.patch"
patch -s -d "$dst/src" -p1 < "$here/driver.patch"
mkdir -p "$dst/src/programs/clearing/src/execution/resting"
cp "$here/page.rs" "$dst/src/programs/clearing/src/execution/resting/"
cp "$here/workload.ts" "$dst/src/tests/rpc-contract/sx-workload.ts"
ln -s "$PWD/packages" "$dst/src/packages"
ln -s "$PWD/node_modules" "$dst/src/node_modules"
ln -s "$PWD/tests/rpc-contract/node_modules" "$dst/src/tests/rpc-contract/node_modules"
# Reuse the existing local-only validator launcher and cleanup trap through finality.
sed -n '1,67p' ops/v03-native-pages.sh | sed 's|^cd .*|cd "$RIVALT_ORDER_ROOT"|' > "$dst/bank.sh"
cat >> "$dst/bank.sh" <<'EOF'
export RIVALT_V03_CLUSTER=1 RIVALT_V03_RISK_SHARDS=32 RIVALT_RPC_FINALITY_TIMEOUT_MS=60000
for step in custody risk-rpc reserves-rpc; do
  node --import tsx "tests/rpc-contract/v03-$step.ts" rpc > "$RIVALT_RUN_DIR/$step.log" 2>&1
done
node --import tsx .local/sx/src/tests/rpc-contract/sx-driver.ts rpc > "$RIVALT_RUN_DIR/storage.log" 2>&1
EOF
bash -n "$dst/bank.sh"
echo "Prepared sources under $dst/src"
