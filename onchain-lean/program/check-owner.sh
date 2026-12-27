#!/usr/bin/env bash
# Rebuild the schema-7 owner subset. A refusal from --kernel is a failure.
set -euo pipefail
if [[ $# -lt 2 || $# -gt 3 || (${3:-} != "" && ${3:-} != --kernel) ]]; then
  echo "usage: $0 COMPILER_DIR RUST_ELF_DIR [--kernel]" >&2
  exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
compiler=$(cd "$1" && pwd)
rust=$(cd "$2" && pwd)
revision=bfc8ff5a86e70d213cff3ab14616caa3e2f3a825
cd "$compiler"
test "$(git rev-parse HEAD)" = "$revision"
test -z "$(git status --porcelain --untracked-files=all)"
test "$(cat lean-toolchain)" = "$(cat "$root/onchain-lean/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build lean-svm cert-diagnostics LeanSVM.CPI LeanSVM.LogData
cd "$root"
(cd onchain-lean && lake build --wfail Venue)
mkdir -p .local
out=$(mktemp -d "$root/.local/phase2-owner.XXXXXX")
echo "Owner replay at $out"
bin="$compiler/.lake/build/bin"
build_path="$out:$root/onchain-lean/.lake/build/lib/lean:$compiler/.lake/build/lib/lean"
(
  export LEAN_PATH="$build_path"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" -o "$out/Owner.olean" "$here/Owner.lean"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" -o "$out/OwnerProof.olean" "$here/OwnerProof.lean"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" -o "$out/OwnerDelegate.olean" "$here/OwnerDelegate.lean"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" "$here/CheckOwner.lean"
  leanchecker --fresh OwnerDelegate
  "$bin/lean-svm" build Owner Program.Owner.entry --certify -o "$out/owner.so"
  (cd "$out" && shasum -a 256 -c "$here/owner.sha256")
)
node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" | tee "$out/signed.log"
if [[ ${3:-} == --kernel ]]; then
  cd "$compiler"
  export LEAN_PATH="$build_path"
  "$bin/cert-diagnostics" Owner Program.Owner.entry "$out/owner.so" >"$out/owner.diag" 2>&1
  "$bin/lean-svm" certify Owner Program.Owner.entry --so "$out/owner.so" --kernel-proof \
    --jobs "${LEAN_NUM_THREADS:-1}" >"$out/owner.kernel" 2>&1 || { tail -4 "$out/owner.kernel"; exit 1; }
  tail -6 "$out/owner.kernel"
fi
