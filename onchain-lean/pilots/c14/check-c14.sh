#!/usr/bin/env bash
# Exact file, signed Rust comparisons, kernel replay and independent import.
set -euo pipefail
if [[ $# != 3 ]]; then
  echo "usage: $0 COMPILER_DIR RUST_ELF_DIR ORDERS_BANK_JSON" >&2
  exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
pilot=$(cd "$here/../.." && pwd)
root=$(cd "$pilot/.." && pwd)
compiler=$(cd "$1" && pwd)
rust=$(cd "$2" && pwd)
bank=$(cd "$(dirname "$3")" && pwd)/$(basename "$3")
test -s "$bank"
revision=0f55135e7beb120ce36c2745a7c93186315c5569
cd "$compiler"
clean() {
  [[ "$(git rev-parse HEAD)" == "$revision" ]] &&
    [[ -z "$(git status --porcelain --untracked-files=all -- LeanSVM Examples CertDiagnostics.lean Main.lean lakefile.toml lake-manifest.json lean-toolchain)" ]] ||
    { echo "Expected the clean C12 compiler at $revision" >&2; exit 1; }
  (cd "$rust" && shasum -a 256 -c "$pilot/pilots/rust.sha256")
}
clean
test "$(cat lean-toolchain)" = "$(cat "$pilot/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build lean-svm cert-diagnostics LeanSVM.Compiler.CertKernel LeanSVM.Compiler.MeaningTcb LeanSVM.Svm.ElfStepBridge \
  LeanSVM.CPI LeanSVM.LogData LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeAttr \
  LeanSVM.Verify.ReplyCheck LeanSVM.Verify.MemBytes LeanSVM.Verify.InputCpiSpecs \
  LeanSVM.Verify.StructUpdateAuto Examples.VaultTransferProof
work=$(mktemp -d "$compiler/.lake/build/rivalt-c14.XXXXXX")
echo "Compiler $revision"
echo "C14 evidence in $work"
mkdir "$work/Pilot"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
module() {
  lean -DautoImplicit=false -DwarningAsError=true -R "$1" -o "$work/$2.olean" "$1/$2.lean"
}
for mod in Terms Select Quotes Proofs; do module "$pilot" "Pilot/$mod"; done
for mod in QuoteFrame QuoteCall; do module "$here/../fork" "$mod"; done
for mod in Pilot/Transfer CallStage CallGuard Before; do module "$here/../c13" "$mod"; done
for mod in Pilot/Fill FillLocal FillCall FillPost FillWalk FillEntry FillMath FillRead FillAllocation FillPolicy; do
  module "$here" "$mod"
done
bin="$compiler/.lake/build/bin"
elf="$work/Fill.so"
"$bin/lean-svm" build Pilot.Fill Pilot.Fill.entry --certify -o "$elf" | tee "$work/build.log"
(cd "$work" && shasum -a 256 -c "$here/elf.sha256")
diag="$work/entry.diag"
"$bin/cert-diagnostics" FillEntry Pilot.Fill.entry "$elf" | tee "$diag"
for stage in 'supplied ELF' strict kernel.extern cell.spill cell.host emitted.spill emitted.host; do
  grep -Fxq "ok $stage" "$diag"
done
compare() {
  (cd "$root" && node --import tsx tests/rpc-contract/lean-execution.ts "$rust" "$bank" "$elf" "$@")
}
compare | tee "$work/focused.log"
# Keep native allocations bounded by using a fresh process per first ask.
for a in 97 98 99 100 101 102 103 104; do compare "$a" || exit 1; done | tee "$work/grid.log"
test "$(grep -c '^grid ' "$work/grid.log")" = 32

hash=$(shasum -a 256 "$elf" | cut -d' ' -f1)
log="$work/entry.kernel"
rc=0
"$bin/lean-svm" certify FillEntry Pilot.Fill.entry --so "$elf" --kernel-proof \
  --jobs "${C14_JOBS:-1}" >"$log" 2>&1 || rc=$?
path=$(sed -n "s/^certificate : //p" "$log")
cert=$(basename "$path" .lean)
dir=$(dirname "$path")
[[ "$cert" =~ ^LsvmKernelCert_[0-9a-f]+$ ]]
[[ "$path" == ".lake/build/cert-cache/$hash/Pilot.Fill.entry_"*"/$cert.lean" ]]
if [[ $rc == 0 ]]; then
  grep -Fxq "kernel-proof PASS: $cert.certifiedElf_so for .so SHA-256 $hash" "$log"
  grep -Fxq "kernel-outputs PASS: $cert.certifiedOutputs_so for .so SHA-256 $hash" "$log"
  out=$dir
else
  # C12's automatic final proof fails at two joins and three deep applications.
  # Refuse any different errors. Preserve the entire original replay.
  grep -Fq 'kernel-proof FAIL (Pilot.Fill.entry)' "$log"
  grep -F 'error:' "$dir/lean.log" >"$work/refusals.log"
  test "$(grep -Fc "$path:" "$work/refusals.log")" = 5
  test "$(wc -l <"$work/refusals.log")" -eq 5
  test "$(grep -Fc 'Tactic `svm_same` failed: values differ' "$work/refusals.log")" = 2
  test "$(grep -Fc 'maximum recursion depth has been reached' "$work/refusals.log")" = 3
  test "$(find "$dir" -name '*.olean' | wc -l)" -eq 170
  echo "Automatic proof refused. Rechecking with two explicit proof steps and local unfolding control."
  out=$(mktemp -d "$work/proof.XXXXXX")
  python3 "$here/complete.py" "$path" "$out/$cert.lean"
  LEAN_PATH="$out:$dir:$LEAN_PATH" lean -s 262144 -DElab.async=false -DmaxRecDepth=65536 -DmaxHeartbeats=2500000 \
    -R "$out" -o "$out/$cert.olean" "$out/$cert.lean" >"$out/replay.log" 2>&1 ||
    { tail -12 "$out/replay.log"; exit 1; }
fi
test -s "$out/$cert.olean"
sed "s/C14_CERT/$cert/g" "$here/CheckedFill.lean.in" >"$work/CheckedFill.lean"
export C14_SUPPLIED_ELF="$elf"
LEAN_PATH="$out:$dir:$LEAN_PATH" lean -s 65536 -DElab.async=false -DwarningAsError=true -R "$work" \
  -o "$work/CheckedFill.olean" "$work/CheckedFill.lean" | tee "$work/checked.log"
clean
(cd "$work" && shasum -a 256 -c "$here/elf.sha256")
echo "C14 pilot checks passed"
