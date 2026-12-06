#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
dest=${R02_RUN_DIR:-.local/r022}
controls=${R02_CONTROL_DIR:-.local/r02}
for role in canonical contextual; do
  mkdir -p "$dest/$role"
  cp "$controls/$role/r02_quote_probe.so" "$dest/$role/"
done
python3 - "$dest" <<'PY'
import hashlib,json,pathlib,sys
root=pathlib.Path(sys.argv[1])
pinned=json.loads(pathlib.Path("research/r02/results/probe-elf.json").read_text())
for role in ("canonical","contextual"):
    assert hashlib.sha256((root/role/"r02_quote_probe.so").read_bytes()).hexdigest()==pinned[role]["sha256"],role
PY
cargo build-sbf --manifest-path research/r02/probe/Cargo.toml --features binding --tools-version v1.52 --arch v0 --sbf-out-dir "$dest/gateway" -- --locked --offline
if [[ "${1:-}" == "--steps" ]]; then
  step_dest="${dest}-step"
  for role in gateway contextual; do
    mkdir -p "$step_dest/$role"
    if [[ ! "$dest/$role/r02_quote_probe.so" -ef "$step_dest/$role/r02_quote_probe.so" ]]; then
      cp "$dest/$role/r02_quote_probe.so" "$step_dest/$role/"
    fi
  done
  # Reuse the first live maker address on this separate bank. Only its ELF differs.
  cargo build-sbf --manifest-path research/r02/probe/Cargo.toml --features stepbook --tools-version v1.52 --arch v0 --sbf-out-dir "$step_dest/canonical" -- --locked --offline
fi
