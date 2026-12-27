#!/usr/bin/env bash
# C11 requires a positive certificate for the sender. The optional observation
# also checks the original 13,208-byte custody fixture and its signed traces.
set -euo pipefail
if [[ $# != 1 && $# != 4 ]] || [[ $# == 4 && $2 != --observe-custody ]]; then
  echo "usage: $0 COMPILER_DIR [--observe-custody PILOT_ELF_DIR RUST_ELF_DIR]" >&2
  exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
pilot=$(cd "$here/../.." && pwd)
compiler=$(cd "$1" && pwd)
if [[ $# == 4 ]]; then
  artifacts=$(cd "$3" && pwd)
  rust=$(cd "$4" && pwd)
  (cd "$artifacts" && shasum -a 256 -c "$pilot/pilots/elf.sha256")
fi
cd "$compiler"
revision=fbc80cb16720ad6a95ea061ddf38a9dd25d2f127
hash=db1dd517caec7f4558f0cf965cf16f560c716d62d99f9e45198f9b7eec5e2191
clean() {
  [[ "$(git rev-parse HEAD)" == "$revision" ]] &&
    [[ -z "$(git status --porcelain --untracked-files=all -- LeanSVM CertDiagnostics.lean Main.lean lakefile.toml lake-manifest.json lean-toolchain)" ]] ||
    { echo "Expected the clean C11 compiler at $revision" >&2; exit 1; }
}
clean
test "$(cat lean-toolchain)" = "$(cat "$pilot/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build lean-svm cert-diagnostics LeanSVM.Compiler.MeaningTcb LeanSVM.Svm.ElfStepBridge \
  LeanSVM.CPI LeanSVM.LogData LeanSVM.Verify.StructUpdateAuto
work=$(mktemp -d "$compiler/.lake/build/rivalt-event-order.XXXXXX")
echo "Compiler $revision"
echo "Event evidence in $work"
mkdir "$work/Pilot"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
cp "$here/Events.lean" "$work/Pilot/Events.lean"
cp "$here/EventOrder.lean" "$here/EventProof.lean" "$work/"
for mod in Pilot/Events EventOrder EventProof; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$work" -o "$work/$mod.olean" "$work/$mod.lean"
done
bin=.lake/build/bin
"$bin/lean-svm" build EventOrder Pilot.EventOrder.entry --certify -o "$work/EventOrder.so"
echo "$hash  $work/EventOrder.so" | shasum -a 256 -c -
"$bin/cert-diagnostics" EventOrder Pilot.EventOrder.entry "$work/EventOrder.so" | tee "$work/diagnostics.log"
for stage in 'supplied ELF' strict kernel.extern cell.spill cell.host emitted.spill emitted.host; do
  grep -Fxq "ok $stage" "$work/diagnostics.log"
done
"$bin/lean-svm" certify EventOrder Pilot.EventOrder.entry --so "$work/EventOrder.so" \
  --kernel-proof --jobs 1 | tee "$work/proof.log"
cert=$(sed -nE "s/^kernel-proof PASS: (LsvmKernelCert_[0-9a-f]+)\\.certifiedElf_so for \\.so SHA-256 $hash$/\\1/p" "$work/proof.log")
[[ "$cert" =~ ^LsvmKernelCert_[0-9a-f]+$ ]]
grep -Fxq "kernel-outputs PASS: $cert.certifiedOutputs_so for .so SHA-256 $hash" "$work/proof.log"
path=$(sed -n "s/^certificate : //p" "$work/proof.log")
[[ "$path" == ".lake/build/cert-cache/$hash/"*"/$cert.lean" ]]
test -s "${path%.lean}.olean"
cat > "$work/CheckedEvents.lean" <<EOF
import $cert
import EventProof
namespace CheckedEvents
open LeanSVM LeanSVM.Svm Pilot.EventOrder
theorem result {c metas signers data progId cpi linked returns z}
    (ran : ElfRan $cert.suppliedElf c metas signers data progId cpi linked returns z) :
    z.finalHost.logs = ordered (instrStart c metas signers data progId cpi linked returns) :=
  machine $cert.certifiedElf_so $cert.certifiedOutputs_so ran
end CheckedEvents
open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "CheckedEvents."
EOF
LEAN_PATH="$(dirname "$path"):$LEAN_PATH" lean -DwarningAsError=true -R "$work" \
  -o "$work/CheckedEvents.olean" "$work/CheckedEvents.lean"
clean
echo "Checked two-event sender for SHA-256 $hash"
if [[ $# == 1 ]]; then exit 0; fi

test "$(shasum -a 256 "$pilot/Pilot/Custody.lean" | cut -d' ' -f1)" = \
  429cc936005887550adf9693ef0fc3d0ae70eb9df1d0a5248b14fa11cc323d7b
cp "$pilot/Pilot/Terms.lean" "$work/Pilot/Terms.lean"
patch -s -F 0 -o "$work/Pilot/EventCustody.lean" "$pilot/Pilot/Custody.lean" "$here/Custody.patch"
for mod in Terms EventCustody; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$work" -o "$work/Pilot/$mod.olean" "$work/Pilot/$mod.lean"
done
"$bin/lean-svm" build Pilot.EventCustody Pilot.EventCustody.entry --certify -o "$work/EventCustody.so"
(cd "$work" && shasum -a 256 -c "$here/event.sha256")
diag="$work/EventCustody.diagnostic"
rc=0
"$bin/cert-diagnostics" Pilot.EventCustody Pilot.EventCustody.entry "$work/EventCustody.so" >"$diag" 2>&1 || rc=$?
test "$rc" = 2
for stage in 'ok supplied ELF' 'ok strict' 'ok kernel.extern' 'ok cell.hostCalls' \
  'rejected cell.spill' 'rejected cell.host' 'rejected emitted.spill' 'rejected emitted.host'; do
  grep -Fx "$stage" "$diag"
done
cp "$artifacts/Quotes.so" "$artifacts/Select.so" "$work/"
(cd "$pilot/.." && node --import tsx tests/rpc-contract/lean-pilots.ts "$rust" "$work" --require-event-parity)
rc=0
"$bin/lean-svm" certify Pilot.EventCustody Pilot.EventCustody.entry --so "$work/EventCustody.so" \
  --kernel-proof --jobs "${EVENT_JOBS:-2}" >"$work/event.kernel" 2>&1 || rc=$?
test "$rc" = 1
event_hash=$(awk '$2 == "EventCustody.so" {print $1}' "$here/event.sha256")
grep -Fx ".so SHA-256 : $event_hash (13208 bytes)" "$work/event.kernel"
grep -F 'kernel-proof FAIL (Pilot.EventCustody.entry): renderCursorCertModule: a load or store of a buffer is not shown to stay off the stack cell' "$work/event.kernel"
clean
echo "Observed custody parity and proof refusal. EventCustody remains uncertified."
