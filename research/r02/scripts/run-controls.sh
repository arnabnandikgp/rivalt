#!/usr/bin/env bash
# Compile an instrumented copy. Never change the checked-out selector.
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
pin=1c42cc8b1b5fc36efa8884b391a8dab21bd8779b
mkdir -p .local/r02
scratch=$(mktemp -d .local/r02/control-trace-XXXXXX)
export CARGO_INCREMENTAL=0 CARGO_PROFILE_TEST_DEBUG=0
git archive "$pin" programs crates tests/fixtures Cargo.toml Cargo.lock rust-toolchain.toml | tar -x -C "$scratch"
python3 research/r02/scripts/instrument_sweep.py "$scratch"
cargo test --offline --locked --manifest-path "$scratch/programs/clearing/Cargo.toml" --features local-durable-intents --test route_quality -- --nocapture > "$scratch/trace.log" 2>&1
python3 research/r02/scripts/read_sweep.py "$scratch/trace.log" > "$scratch/sweep.jsonl"
cp research/r02/fixtures/*.py "$scratch/"
PYTHONDONTWRITEBYTECODE=1 python3 "$scratch/r01_solver_experiment.py" > "$scratch/r01.json"
cmp "$scratch/r01.json" research/r02/results/r01.json
gzip -dc research/r02/raw/release-l17.jsonl.gz | cmp - "$scratch/sweep.jsonl"
cp "$scratch/sweep.jsonl" .local/r02/sweep.jsonl
shasum -a 256 "$scratch/sweep.jsonl"
