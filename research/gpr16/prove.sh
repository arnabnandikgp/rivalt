#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export PATH="$PWD/.tools/kani/bin:$PATH"
mkdir -p target/obligations16
cp research/gpr16/proofs.rs target/obligations16/
(cd target/obligations16 && kani proofs.rs >proofs.log 2>&1)
tail -3 target/obligations16/proofs.log
test "$(grep -c 'Status: SATISFIED' target/obligations16/proofs.log)" -eq 4
