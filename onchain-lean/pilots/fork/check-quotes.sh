#!/usr/bin/env bash
# C10 checks the original Quotes artifact. Neither a matching rejection nor
# a successful source check alone passes this gate.
set -euo pipefail
if [[ $# != 2 ]]; then echo "usage: $0 COMPILER_DIR PILOT_ELF_DIR" >&2; exit 2; fi
pilot=$(cd "$(dirname "$0")/../.." && pwd)
compiler=$(cd "$1" && pwd)
artifacts=$(cd "$2" && pwd)
revision=de24ed7e5da09d768911327839d64e679324f0a7
hash=$(awk '$2 == "Quotes.so" { print $1 }' "$pilot/pilots/elf.sha256")
[[ "$hash" =~ ^[0-9a-f]{64}$ ]]
cd "$compiler"
clean() {
  [[ "$(git rev-parse HEAD)" == "$revision" ]] &&
    [[ -z "$(git status --porcelain --untracked-files=all -- LeanSVM CertDiagnostics.lean Main.lean lakefile.toml lake-manifest.json lean-toolchain)" ]] &&
    [[ "$(shasum -a 256 "$artifacts/Quotes.so" | cut -d' ' -f1)" == "$hash" ]] ||
    { echo "Unexpected compiler revision, dirty compiler or changed Quotes.so" >&2; exit 1; }
}
clean
test "$(cat lean-toolchain)" = "$(cat "$pilot/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build lean-svm cert-diagnostics LeanSVM.Compiler.MeaningTcb LeanSVM.Svm.ElfStepBridge \
  LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeAttr LeanSVM.Verify.ReplyCheck LeanSVM.Verify.MemBytes
work=$(mktemp -d "$compiler/.lake/build/rivalt-quotes.XXXXXX")
echo "Compiler $revision"
echo "Quote evidence in $work"
mkdir "$work/Pilot"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
for mod in Terms Select Quotes Proofs; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$pilot" -o "$work/Pilot/$mod.olean" "$pilot/Pilot/$mod.lean"
done
proofs="$pilot/pilots/fork"
for mod in QuoteFrame QuotePlan QuoteCall QuoteProof QuoteRead QuoteEffect QuoteTrace QuotePair QuoteEntry; do
  lean -DwarningAsError=true -R "$proofs" -o "$work/$mod.olean" "$proofs/$mod.lean"
done

bin=.lake/build/bin
"$bin/cert-diagnostics" QuoteProof Pilot.Quotes.entry "$artifacts/Quotes.so" | tee "$work/diagnostics.log"
for stage in 'supplied ELF' strict kernel.extern cell.spill cell.host emitted.spill emitted.host; do
  grep -Fxq "ok $stage" "$work/diagnostics.log"
done
"$bin/lean-svm" certify QuoteProof Pilot.Quotes.entry --so "$artifacts/Quotes.so" \
  --kernel-proof --jobs "${QUOTE_JOBS:-2}" | tee "$work/proof.log"
cert=$(sed -nE "s/^kernel-proof PASS: (LsvmKernelCert_[0-9a-f]+)\\.certifiedElf_so for \\.so SHA-256 $hash$/\\1/p" "$work/proof.log")
[[ "$cert" =~ ^LsvmKernelCert_[0-9a-f]+$ ]]
grep -Fxq "kernel-outputs PASS: $cert.certifiedOutputs_so for .so SHA-256 $hash" "$work/proof.log"
path=$(sed -n "s/^certificate : //p" "$work/proof.log")
[[ "$path" == ".lake/build/cert-cache/$hash/"*"/$cert.lean" ]]
test -s "${path%.lean}.olean"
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
clean
echo "Checked Quotes for SHA-256 $hash"
