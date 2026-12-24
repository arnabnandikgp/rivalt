#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
export PATH="$PWD/.tools/kani/bin:$PATH"
out=target/gpr17/kani
mkdir -p "$out"
cp research/gpr17/{rules,proofs}.rs "$out/"
cd "$out"
kani --version
kani proofs.rs >proofs.log 2>&1
tail -4 proofs.log
test "$(grep -c 'Status: SATISFIED' proofs.log)" -eq 11
