#!/usr/bin/env bash
# Offline checks for the tracked GPR16 evidence and bounded models.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
for script in research/gpr16/*.sh; do bash -n "$script"; done
rustfmt --edition 2021 --check research/gpr16/{proofs,recovery}.rs
node_modules/.bin/tsc --noEmit --strict --skipLibCheck --target es2023 \
  --module esnext --moduleResolution bundler --types node \
  tests/rpc-contract/gpr16.ts packages/indexer/test/gpr16.ts
python3 -B research/gpr16/audit.py
bash research/gpr16/prove.sh
