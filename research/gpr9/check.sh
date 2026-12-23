#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
bash research/gpr8/check.sh
python3 -B research/gpr9/compare.py
