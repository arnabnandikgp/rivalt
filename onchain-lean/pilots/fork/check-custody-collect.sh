#!/usr/bin/env bash
# Source-only companion to the C12 binary comparison. It has its own verdict.
set -euo pipefail
if [[ $# != 1 ]]; then echo "usage: $0 COMPILER_DIR" >&2; exit 2; fi
here=$(cd "$(dirname "$0")" && pwd)
pilot=$(cd "$here/../.." && pwd)
compiler=$(cd "$1" && pwd)
revision=0f55135e7beb120ce36c2745a7c93186315c5569
cd "$compiler"
clean() {
  [[ "$(git rev-parse HEAD)" == "$revision" ]] &&
    [[ -z "$(git status --porcelain --untracked-files=all -- LeanSVM lakefile.toml lake-manifest.json lean-toolchain)" ]] &&
    [[ "$(shasum -a 256 "$pilot/Pilot/Custody.lean" | cut -d' ' -f1)" == \
      429cc936005887550adf9693ef0fc3d0ae70eb9df1d0a5248b14fa11cc323d7b ]] ||
    { echo "Expected the unchanged custody pilot and clean C12 compiler" >&2; exit 1; }
}
clean
test "$(cat lean-toolchain)" = "$(cat "$pilot/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build LeanSVM.CPI LeanSVM.Verify.Layout LeanSVM.Verify.LoopAutoCore LeanSVM.Verify.StructUpdateAuto
work=$(mktemp -d "$compiler/.lake/build/custody-collect.XXXXXX")
echo "Source evidence in $work"
mkdir "$work/Pilot"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
for mod in Terms Custody; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$pilot" -o "$work/Pilot/$mod.olean" "$pilot/Pilot/$mod.lean"
done
for mod in CustodyWalk CustodyFrame CustodyCollect; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" -o "$work/$mod.olean" "$here/$mod.lean"
done
clean
echo "Checked Pilot.CustodyCollect.result at source level only"
