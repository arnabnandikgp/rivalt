#!/usr/bin/env bash
# Rebuild the local journal and regenerate all reports that need no validator.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
p=research/gpr17
out=target/gpr17/review
mkdir -p "$out"
bash "$p/check.sh"
python3 -B "$p/proof_summary.py" target/gpr17/kani/proofs.log "$out/proofs.json"
cmp "$p/evidence/proofs.json" "$out/proofs.json"
python3 -B "$p/close.py" "$p/evidence" "$out"
for item in P G close; do cmp "$out/$item.json" "$p/evidence/$item.json"; done
python3 -B "$p/decision.py" --close "$out/scorecard.json"
# The two older local images use their own build. All source hashes and the
# newly built journal can be checked independently of those images.
grep -v -E '  target/(control|gpr16)/' "$p/witness.sha256" | shasum -a 256 -c -
