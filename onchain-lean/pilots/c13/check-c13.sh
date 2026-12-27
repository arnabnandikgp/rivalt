#!/usr/bin/env bash
# Build in a fresh directory. The kernel must accept both supplied files.
set -euo pipefail
if [[ $# != 3 ]]; then
  echo "usage: $0 COMPILER_DIR PILOT_ELF_DIR RUST_ELF_DIR" >&2
  exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
pilot=$(cd "$here/../.." && pwd)
root=$(cd "$pilot/.." && pwd)
compiler=$(cd "$1" && pwd)
artifacts=$(cd "$2" && pwd)
rust=$(cd "$3" && pwd)
revision=0f55135e7beb120ce36c2745a7c93186315c5569
cd "$compiler"
clean() {
  [[ "$(git rev-parse HEAD)" == "$revision" ]] &&
    [[ -z "$(git status --porcelain --untracked-files=all -- LeanSVM Examples CertDiagnostics.lean Main.lean lakefile.toml lake-manifest.json lean-toolchain)" ]] ||
    { echo "Expected the clean C12 compiler at $revision" >&2; exit 1; }
  (cd "$artifacts" && shasum -a 256 -c "$pilot/pilots/elf.sha256")
  test "$(shasum -a 256 "$pilot/Pilot/Custody.lean" | cut -d' ' -f1)" = \
    429cc936005887550adf9693ef0fc3d0ae70eb9df1d0a5248b14fa11cc323d7b
}
clean
test "$(cat lean-toolchain)" = "$(cat "$pilot/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build lean-svm cert-diagnostics LeanSVM.Compiler.MeaningTcb LeanSVM.Svm.ElfStepBridge \
  LeanSVM.LogData LeanSVM.Verify.CpiSafeAttr LeanSVM.Verify.InputCpiSpecs \
  LeanSVM.Verify.StructUpdateAuto Examples.CheckedDeposit Examples.VaultTransferProof \
  Examples.VaultTransferSigner
work=$(mktemp -d "$compiler/.lake/build/rivalt-c13.XXXXXX")
echo "Compiler $revision"
echo "C13 evidence in $work"
mkdir "$work/Pilot"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
cp "$pilot/Pilot/Terms.lean" "$pilot/Pilot/Proofs.lean" "$here/Pilot/Transfer.lean" "$work/Pilot/"
patch -s -F 0 -o "$work/Pilot/Custody.lean" "$pilot/Pilot/Custody.lean" "$here/Custody.patch"
patch -s -F 0 -o "$work/Pilot/EventCustody.lean" "$work/Pilot/Custody.lean" "$here/EventCustody.patch"
patch -s -F 0 -o "$work/Pilot/Events.lean" "$here/../fork/Events.lean" "$here/Events.patch"
for mod in Terms Proofs Transfer Custody Events EventCustody; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$work" -o "$work/Pilot/$mod.olean" "$work/Pilot/$mod.lean"
done
for mod in CallStage CallGuard Before Visits Route ParseNine EntryProofs Rewrite Admission; do
  lean -DwarningAsError=true -R "$here" -o "$work/$mod.olean" "$here/$mod.lean"
done
bin="$compiler/.lake/build/bin"
for name in Custody EventCustody; do
  "$bin/lean-svm" build "Pilot.$name" "Pilot.$name.entry" --certify -o "$work/$name.so"
done
(cd "$work" && shasum -a 256 -c "$here/elf.sha256")
cp "$artifacts/Select.so" "$artifacts/Quotes.so" "$work/"
for mode in observe require-event-parity; do
  (cd "$root" && node --import tsx tests/rpc-contract/lean-pilots.ts "$rust" "$work" "--$mode" --c13) | tee "$work/$mode.log"
done
for name in Custody EventCustody; do
  elf="$work/$name.so"
  hash=$(shasum -a 256 "$elf" | cut -d' ' -f1)
  diag="$work/$name.diag"
  log="$work/$name.kernel"
  "$bin/cert-diagnostics" EntryProofs "Pilot.$name.entry" "$elf" >"$diag" 2>&1
  "$bin/lean-svm" certify EntryProofs "Pilot.$name.entry" --so "$elf" --kernel-proof \
    --jobs "${C13_JOBS:-1}" >"$log" 2>&1 || { tail -10 "$log"; exit 1; }
  tail -6 "$log"
  for stage in 'supplied ELF' strict kernel.extern cell.spill cell.host emitted.spill emitted.host; do
    grep -Fxq "ok $stage" "$diag"
  done
  cert=$(sed -nE "s/^kernel-proof PASS: (LsvmKernelCert_[0-9a-f]+)\.certifiedElf_so for \.so SHA-256 $hash$/\1/p" "$log")
  [[ "$cert" =~ ^LsvmKernelCert_[0-9a-f]+$ ]]
  grep -Fxq "kernel-outputs PASS: $cert.certifiedOutputs_so for .so SHA-256 $hash" "$log"
  path=$(sed -n "s/^certificate : //p" "$log")
  [[ "$path" == ".lake/build/cert-cache/$hash/"*"/$cert.lean" ]]
  test -s "${path%.lean}.olean"
  if [[ $name == EventCustody ]]; then
    cat >"$work/CheckedAdmission.lean" <<EOF
import $cert
import Admission
namespace CheckedAdmission
open LeanSVM LeanSVM.Svm Pilot.Admission
theorem result {c metas signers data progId cpi linked returns z}
    (ran : ElfRan $cert.suppliedElf c metas signers data progId cpi linked returns z) :
    Outcome (instrStart c metas signers data progId cpi linked returns) z :=
  machine $cert.certifiedElf_so $cert.certifiedOutputs_so ran
end CheckedAdmission
open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "CheckedAdmission."
EOF
    LEAN_PATH="$(dirname "$path"):$LEAN_PATH" lean -DwarningAsError=true -R "$work" \
      -o "$work/CheckedAdmission.olean" "$work/CheckedAdmission.lean"
  fi
done
clean
(cd "$work" && shasum -a 256 -c "$here/elf.sha256")
echo "Both C13 binary and successful-output pairs passed"
