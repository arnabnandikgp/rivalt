#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
bash -n research/gpr11/build.sh
bash -n research/gpr11/native.sh
for f in research/gpr11/*.rs; do rustfmt --edition 2021 --check "$f"; done
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext \
  --moduleResolution bundler --types node tests/rpc-contract/gpr{3,7,8,9,10,11}.ts
mkdir -p target/lemmas11
cp research/gpr11/{math,proofs}.rs target/lemmas11/
export PATH="$PWD/.tools/kani/bin:$PATH"
(cd target/lemmas11 && kani proofs.rs >proofs.log 2>&1)
tail -2 target/lemmas11/proofs.log
test "$(grep -c 'Status: SATISFIED' target/lemmas11/proofs.log)" -eq 6
python3 -B research/gpr11/audit.py >target/validated11.json
diff -u research/gpr11/evidence/results.json target/validated11.json
echo 'Matched the independent ledger, signed events, workload metrics and host experiments.'
