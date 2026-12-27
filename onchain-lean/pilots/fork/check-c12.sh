#!/usr/bin/env bash
# C12. One compiler, the three original artifacts and the C07 event variant.
# Exit 3 is reserved for a complete observation with a known proof refusal.
set -euo pipefail
if [[ $# != 3 ]]; then
  echo "usage: $0 COMPILER_DIR PILOT_ELF_DIR EVENT_ELF_DIR" >&2
  exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
pilot=$(cd "$here/../.." && pwd)
compiler=$(cd "$1" && pwd)
artifacts=$(cd "$2" && pwd)
event=$(cd "$3" && pwd)
revision=0f55135e7beb120ce36c2745a7c93186315c5569
cd "$compiler"
clean() {
  [[ "$(git rev-parse HEAD)" == "$revision" ]] &&
    [[ -z "$(git status --porcelain --untracked-files=all -- LeanSVM CertDiagnostics.lean Main.lean lakefile.toml lake-manifest.json lean-toolchain)" ]] ||
    { echo "Expected the clean C12 compiler at $revision" >&2; exit 1; }
  (cd "$artifacts" && shasum -a 256 -c "$pilot/pilots/elf.sha256")
  (cd "$event" && shasum -a 256 -c "$here/event.sha256")
}
clean
test "$(cat lean-toolchain)" = "$(cat "$pilot/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build lean-svm cert-diagnostics LeanSVM.Compiler.MeaningTcb LeanSVM.Svm.ElfStepBridge \
  LeanSVM.CPI LeanSVM.LogData LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeAttr \
  LeanSVM.Verify.ReplyCheck LeanSVM.Verify.MemBytes LeanSVM.Verify.StructUpdateAuto
work=$(mktemp -d "$compiler/.lake/build/rivalt-c12.XXXXXX")
echo "Compiler $revision"
echo "C12 evidence in $work"
mkdir "$work/Pilot"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
for mod in Terms Custody Select Quotes Proofs; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$pilot" -o "$work/Pilot/$mod.olean" "$pilot/Pilot/$mod.lean"
done
test "$(shasum -a 256 "$pilot/Pilot/Custody.lean" | cut -d' ' -f1)" = \
  429cc936005887550adf9693ef0fc3d0ae70eb9df1d0a5248b14fa11cc323d7b
cp "$here/Events.lean" "$work/Pilot/Events.lean"
patch -s -F 0 -o "$work/Pilot/EventCustody.lean" "$pilot/Pilot/Custody.lean" "$here/Custody.patch"
for mod in Events EventCustody; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$work" -o "$work/Pilot/$mod.olean" "$work/Pilot/$mod.lean"
done
for mod in QuoteFrame QuotePlan QuoteCall QuoteProof QuoteRead QuoteEffect QuoteTrace QuotePair QuoteEntry; do
  lean -DwarningAsError=true -R "$here" -o "$work/$mod.olean" "$here/$mod.lean"
done
bind_quotes() {
cat > "$work/CheckedQuotes.lean" <<EOF
import $cert
import QuoteEntry
namespace CheckedQuotes
open LeanSVM LeanSVM.Svm Pilot.QuoteGuard
theorem result {c metas signers data progId cpi linked returns z}
    (ran : ElfRan $cert.suppliedElf c metas signers data progId cpi linked returns z) :
    Outcome (instrStart c metas signers data progId cpi linked returns) z :=
  machine $cert.certifiedElf_so $cert.certifiedOutputs_so ran
end CheckedQuotes
open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "CheckedQuotes."
EOF
LEAN_PATH="$(dirname "$path"):$LEAN_PATH" lean -DwarningAsError=true -R "$work" \
  -o "$work/CheckedQuotes.olean" "$work/CheckedQuotes.lean"
}
bin=.lake/build/bin
count=0
events=0
for name in Custody EventCustody Select Quotes; do
  program=Pilot.$name
  mod=$program
  if [[ $name == Quotes ]]; then mod=QuoteProof; fi
  elf="$artifacts/$name.so"
  if [[ $name == EventCustody ]]; then elf="$event/$name.so"; fi
  hash=$(shasum -a 256 "$elf" | cut -d' ' -f1)
  size=$(wc -c < "$elf" | tr -d ' ')
  echo "Checking $program.entry on $hash"
  diag="$work/$name.diagnostic"
  log="$work/$name.kernel"
  rc=0
  "$bin/cert-diagnostics" "$mod" "$program.entry" "$elf" >"$diag" 2>&1 || rc=$?
  [[ $rc == 0 || $rc == 2 ]] || { tail -10 "$diag"; exit 1; }
  for stage in 'supplied ELF' strict kernel.extern; do grep -Fxq "ok $stage" "$diag"; done
  proof_rc=0
  "$bin/lean-svm" certify "$mod" "$program.entry" --so "$elf" --kernel-proof \
    --jobs "${C12_JOBS:-2}" >"$log" 2>&1 || proof_rc=$?
  tail -6 "$log"
  if [[ $proof_rc == 0 ]]; then
    test "$rc" = 0
    for stage in cell.spill cell.host emitted.spill emitted.host; do grep -Fxq "ok $stage" "$diag"; done
    cert=$(sed -nE "s/^kernel-proof PASS: (LsvmKernelCert_[0-9a-f]+)\\.certifiedElf_so for \\.so SHA-256 $hash$/\\1/p" "$log")
    [[ "$cert" =~ ^LsvmKernelCert_[0-9a-f]+$ ]]
    grep -Fxq "kernel-outputs PASS: $cert.certifiedOutputs_so for .so SHA-256 $hash" "$log"
    path=$(sed -n "s/^certificate : //p" "$log")
    [[ "$path" == ".lake/build/cert-cache/$hash/"*"/$cert.lean" ]]
    test -s "${path%.lean}.olean"
    if [[ $name == Quotes ]]; then bind_quotes; fi
    if [[ $name == EventCustody ]]; then events=1; else count=$((count+1)); fi
  else
    [[ $proof_rc == 1 && $rc == 2 && ( $name == Custody || $name == EventCustody ) ]]
    grep -Fxq ".so SHA-256 : $hash ($size bytes)" "$log"
    grep -Fq "kernel-proof FAIL ($program.entry): renderCursorCertModule: a load or store of a buffer is not shown to stay off the stack cell" "$log"
    for stage in cell emitted; do
      grep -Fxq "rejected $stage.spill" "$diag"
      if [[ $name == Custody ]]; then
        grep -Fxq "ok $stage.host" "$diag"
      else
        grep -Fxq "rejected $stage.host" "$diag"
        grep -Fxq "ok $stage.logFields" "$diag"
        grep -Fq "rejected $stage.buffer sol_memcpy_" "$diag"
      fi
    done
  fi
done
clean
echo "$count/3 original pilots certified, $events/1 event variant certified"
[[ $count == 3 && $events == 1 ]] || exit 3
