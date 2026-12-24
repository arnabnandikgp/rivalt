#!/usr/bin/env bash
# Offline comparisons. Does not start a validator or submit signed messages.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
mkdir -p target/gpr14
for file in research/gpr14/*.sh; do bash -n "$file"; done
rustfmt --edition 2021 --check research/gpr14/bank/src/lib.rs research/gpr14/bridge.rs
rustfmt --edition 2021 --config skip_children=true --check research/gpr14/proofs.rs
node --check tests/rpc-contract/gpr14-discover.mjs
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr14.ts
mkdir -p target/lemmas14
cp research/gpr14/bank/src/math.rs research/gpr14/proofs.rs target/lemmas14/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas14 && kani proofs.rs >proofs.log 2>&1)
tail -2 target/lemmas14/proofs.log
test "$(grep -c 'Status: SATISFIED' target/lemmas14/proofs.log)" -eq 6
cargo build --locked -p rivalt-v03-core --features unified
rustc --edition 2021 research/gpr12/orders.rs -L dependency=target/debug/deps \
  --extern rivalt_v03_core=target/debug/librivalt_v03_core.rlib -o target/gpr14/orders
target/gpr14/orders
python3 -B research/gpr14/route_check.py
for name in audit screen service; do
  driver="$name"
  if [[ "$name" == audit ]]; then driver=audit14; fi
  python3 -B "research/gpr14/$driver.py" >"target/gpr14/$name.json"
  diff -u "research/gpr14/evidence/$name.json" "target/gpr14/$name.json"
  echo "Matched GPR14 $name"
done
