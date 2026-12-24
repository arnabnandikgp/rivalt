#!/usr/bin/env bash
# Validate the author's original local run set. These directories are intentionally ignored.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
mkdir -p target/gpr14
python3 -B research/gpr14/observe.py .local/{pilot14,hot14,wide14,rotate14,supply14,again14t,again14g,matrix14a,matrix14b,fused14,early14} >target/gpr14/native.json
python3 -B research/gpr14/controls.py .local/base14 .local/basehot14 >target/gpr14/controls.json
python3 -B research/gpr14/route_check.py .local/route14 .local/pilot14 >target/gpr14/route.json
python3 -B research/gpr14/timing.py .local/{base14,basehot14,wide14,hot14,early14,fused14,route14} >target/gpr14/timing.json
if [[ "${1:-}" == --fresh ]]; then
    python3 -B research/gpr14/audit14.py target/gpr14 >target/gpr14/fresh-audit.json
    echo "Validated fresh observations in target/gpr14"
    exit 0
fi
for name in native controls route timing; do
    cmp "target/gpr14/$name.json" "research/gpr14/evidence/$name.json"
done
echo "Matched all local run summaries."
