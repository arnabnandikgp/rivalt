#!/usr/bin/env bash
# Offline checks against the committed evidence. Does not start a validator.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
mkdir -p target/gpr15
for file in research/gpr15/*.sh; do bash -n "$file"; done
rustfmt --edition 2021 --check research/gpr15/bank/src/lib.rs research/gpr15/risk.rs
rustfmt --edition 2021 --config skip_children=true --check research/gpr15/proofs.rs
node --check tests/rpc-contract/gpr15-resume.mjs
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 --module esnext --moduleResolution bundler --types node tests/rpc-contract/gpr15.ts
cargo build --locked -p rivalt-v03-core --features unified
rustc --edition 2021 research/gpr15/risk.rs -L dependency=target/debug/deps \
  --extern rivalt_v03_core=target/debug/librivalt_v03_core.rlib -o target/gpr15/risk
for name in audit views layers study; do
  driver=$name
  if [[ "$name" == audit ]]; then driver=reconcile; fi
  python3 -B "research/gpr15/$driver.py" >"target/gpr15/$name.json"
  diff -u "research/gpr15/evidence/$name.json" "target/gpr15/$name.json"
  echo "Matched GPR15 $name"
done
bash research/gpr15/prove.sh
