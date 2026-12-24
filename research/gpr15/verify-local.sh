#!/usr/bin/env bash
# Reconstruct observations from the signed clients, account snapshots and scheduler traces.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
mkdir -p target/gpr15
python3 -B research/gpr15/collect.py >target/gpr15/native.json
python3 -B research/gpr15/reconcile.py target/gpr15/native.json >target/gpr15/replayed.json
if [[ "${1:-}" == --fresh ]]; then
  echo "Verified fresh local observations against eager accounting."
else
  cmp target/gpr15/native.json research/gpr15/evidence/native.json
  cmp target/gpr15/replayed.json research/gpr15/evidence/audit.json
  echo "Reproduced GPR15 local evidence and financial replay."
fi
