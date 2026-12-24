#!/usr/bin/env bash
# Offline checks use the compact observations. Native re-execution requires a fresh run name.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
for file in research/gpr12/*.sh; do bash -n "$file"; done
for file in research/gpr12/*.rs; do rustfmt --edition 2021 --check "$file"; done
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext \
  --moduleResolution bundler --types node tests/rpc-contract/gpr{3,7,8,9,10,11,12}.ts
cargo build --locked -p rivalt-v03-core --features unified
rustc --edition 2021 research/gpr12/orders.rs -L dependency=target/debug/deps \
  --extern rivalt_v03_core=target/debug/librivalt_v03_core.rlib -o target/orders12
target/orders12
mkdir -p target/lemmas12
cp research/gpr12/{partition,proofs}.rs target/lemmas12/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas12 && kani proofs.rs >proofs.log 2>&1)
tail -2 target/lemmas12/proofs.log
test "$(grep -c 'Status: SATISFIED' target/lemmas12/proofs.log)" -eq 5
for name in books activity envelopes matching audit; do
  python3 -B "research/gpr12/$name.py" >"target/$name-validated12.json"
  diff -u "research/gpr12/evidence/$name.json" "target/$name-validated12.json"
done
echo 'Matched GPR12 reference books, service traces and signed observations.'
