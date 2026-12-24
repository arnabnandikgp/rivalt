#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
python3 -B research/gpr15/local.py 15 serial verifyserial 38600 10000-10000
python3 -B research/gpr15/local.py 15 workers verifyteam 38700 10000-10000
GPR15_WORKERS=2 python3 -B research/gpr15/local.py 15 live verifylive 38800 500-0 10000-10000
