#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
p=research/gpr17
out=target/gpr17
mkdir -p "$out"
python3 -B "$p/test_plan.py"
cargo build --locked -p rivalt-v03-core --features unified
rustc --edition 2021 --extern rivalt_v03_core=target/debug/librivalt_v03_core.rlib -C overflow-checks=yes "$p/host.rs" -o "$out/host"
"$out/host" >"$out/host.csv"
python3 -B "$p/oracle.py" "$out"
python3 -B "$p/census.py" "$out"
bash "$p/prove.sh"
bash "$p/build.sh"
export GPR17_ID="$(solana-keygen pubkey "$out/gpr17_bank-keypair.json")"
node --import tsx tests/rpc-contract/gpr17-journal.ts
if test -f "$p/evidence/native.json"; then
  python3 -B "$p/review.py" "$p/evidence/native.json"
  for report in grid vectors census; do cmp "$out/$report.json" "$p/evidence/$report.json"; done
fi
