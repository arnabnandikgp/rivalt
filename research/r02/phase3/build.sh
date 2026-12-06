#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
dest=${R02_RUN_DIR:-.local/r023}
controls=${R02_CONTROL_DIR:-.local/r02}
for role in canonical contextual; do
  mkdir -p "$dest/$role"
  cp "$controls/$role/r02_quote_probe.so" "$dest/$role/"
done
python3 - "$dest" <<'PY'
import hashlib, json, pathlib, sys
pins=json.loads(pathlib.Path("research/r02/results/probe-elf.json").read_text())
for role in ("canonical","contextual"):
    assert hashlib.sha256((pathlib.Path(sys.argv[1])/role/"r02_quote_probe.so").read_bytes()).hexdigest()==pins[role]["sha256"]
PY
cargo build-sbf --manifest-path research/r02/probe/Cargo.toml --features finance --tools-version v1.52 --arch v0 --sbf-out-dir "$dest/gateway" -- --locked --offline
