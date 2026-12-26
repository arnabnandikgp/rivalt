#!/usr/bin/env bash
# Derive each public profile from the pinned Anchor sources.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
test "$(anchor --version)" = 'anchor-cli 2.0.0-rc.2'
mode=${1:---check}
[[ "$mode" == --write || "$mode" == --check ]]
mkdir -p .local
scratch=$(mktemp -d "$PWD/.local/idl-XXXXXXXX")
trap 'rm -r "$scratch"' EXIT
export CARGO_INCREMENTAL=0 CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0
generate() {
  local name="$1" program="$2" features="$3"
  anchor idl build -p "$program" -o "$scratch/$name.json" -- --locked --features "$features"
}
generate clearing rivalt_v03_clearing local-settlement
generate clearing-exact rivalt_v03_clearing local-exact-lane-cash
generate clearing-cross rivalt_v03_clearing local-cross-sessions
generate clearing-orders rivalt_v03_clearing local-durable-intents
generate clearing-unified rivalt_v03_clearing local-unified
generate clearing-recovery rivalt_v03_clearing local-recovery
python3 ops/recovery-idl.py "$scratch"
generate maker rivalt_v03_maker local-pricing
generate test-oracle rivalt_v03_test_oracle local-marks
python3 ops/profile-idl.py "$scratch/clearing.json" "$scratch/clearing-exact.json" "$scratch/clearing-cross.json" "$scratch/clearing-orders.json"
for path in "$scratch"/*.json; do
  target="idl/${path##*/}"
  if [[ "$mode" == --write ]]; then cp "$path" "$target"; else cmp "$path" "$target"; fi
done
