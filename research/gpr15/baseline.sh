#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
bash research/gpr14/build.sh
bash research/gpr14/bridge.sh
python3 research/gpr15/local.py 14 normal p15quiet 35000 500-500 10000-10000 25000-25000
python3 research/gpr15/local.py 14 active p15active 35100 10000-10000
python3 research/gpr15/local.py 14 window p15window 35200 500-0
python3 research/gpr15/local.py 14 bridge p15route 35300 500-500
