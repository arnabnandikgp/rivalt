#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export PATH="$PWD/.tools/kani/bin:$PATH"
mkdir -p target/obligations15
cp research/gpr15/bank/src/math.rs research/gpr15/proofs.rs target/obligations15/
(cd target/obligations15 && kani proofs.rs >proofs.log 2>&1)
tail -2 target/obligations15/proofs.log
test "$(grep -c 'Status: SATISFIED' target/obligations15/proofs.log)" -eq 6
