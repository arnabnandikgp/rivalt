#!/usr/bin/env bash
# Run after local setup. Native trial replay uses only the committed summaries.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
mkdir -p target/gpr13
for file in research/gpr13/*.sh; do bash -n "$file"; done
rustfmt --edition 2021 --check research/gpr13/bank/src/lib.rs
rustfmt --edition 2021 --check --config skip_children=true research/gpr13/proofs.rs
node --check tests/rpc-contract/gpr13-discover.mjs
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr13.ts
mkdir -p target/lemmas13
cp research/gpr13/bank/src/math.rs research/gpr13/proofs.rs target/lemmas13/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas13 && kani proofs.rs >proofs.log 2>&1)
tail -2 target/lemmas13/proofs.log
test "$(grep -c 'Status: SATISFIED' target/lemmas13/proofs.log)" -eq 5
for name in audit deferred capital stress progress; do
  python3 -B "research/gpr13/$name.py" >"target/gpr13/$name.json"
  diff -u "research/gpr13/evidence/$name.json" "target/gpr13/$name.json"
  echo "Matched GPR13 $name"
done
