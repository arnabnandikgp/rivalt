#!/usr/bin/env bash
# Reproduce a small subset of the pinned compiler's check-certify-kernel.sh.
# Each input is its upstream fixture. Nothing here certifies a Rivalt handler.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -B audit/inventory.py
pin=$(python3 -c 'import json; print(json.load(open("audit/scope.json"))["compiler"]["rev"])')
case "${1:-all}" in
  --prepare|--fixtures|all) ;;
  *) echo "usage: $0 [--prepare|--fixtures]" >&2; exit 2 ;;
esac
lake env true
cd .lake/packages/lean-svm
test "$(git rev-parse HEAD)" = "$pin"
git diff --exit-code HEAD -- LeanSVM LeanSVM.lean Main.lean lakefile.toml
if [[ "${1:-all}" != --fixtures ]]; then
  lake build lean-svm LeanSVM.Compiler.MeaningTcb LeanSVM.Svm.ElfStepBridge \
    LeanSVM.Svm.RealBytesChainProg LeanSVM.Svm.CertSyscallProg LeanSVM.CPI
fi
if [[ "${1:-all}" == --prepare ]]; then exit 0; fi
cli=.lake/build/bin/lean-svm
work=$(mktemp -d .lake/build/rivalt-check.XXXXXX)
echo "Compiler fixtures in $work"
mod=LeanSVM.Svm.RealBytesChainProg
entry=$mod.helperCertFixtureEntry
lake env "$cli" build "$mod" "$entry" -o "$work/helper.so" --certify
lake env "$cli" certify "$mod" "$entry" --so "$work/helper.so" --kernel-proof --jobs 2 \
  | tee "$work/checked.log"
grep -Eq 'kernel-proof PASS: LsvmKernelCert_[0-9a-f]+\.certifiedElf_so ' "$work/checked.log"
# A different artifact must fail specifically on the equality of the supplied bytes.
python3 -c 'from pathlib import Path
import sys
path = Path(sys.argv[1])
data = bytearray((path / "helper.so").read_bytes())
data[200] ^= 1
(path / "different.so").write_bytes(data)' "$work"
if lake env "$cli" certify "$mod" "$entry" --so "$work/different.so" --kernel-proof --jobs 2 \
  > "$work/different.log" 2>&1; then
  echo "Certificate unexpectedly accepted different bytes" >&2
  exit 1
fi
grep -Fq 'decide (fullCert.elfBytes.data.toList = suppliedElf.data.toList)' "$work/different.log" ||
  { cat "$work/different.log"; exit 1; }
echo "Different ELF rejected on byte equality"
# A changed result requires a review of the compiler boundary and findings register.
mod=LeanSVM.Svm.CertSyscallProg
if lake env "$cli" certify "$mod" "$mod.invokeEntry" --kernel-proof --jobs 2 \
    > "$work/cpi.log" 2>&1; then
  echo "CPI certificate now accepted. Reassess the verification boundary." >&2
  exit 1
fi
grep -Fq 'unsupported syscall' "$work/cpi.log" || { cat "$work/cpi.log"; exit 1; }
echo "CPI certification remains unsupported for the upstream invoke fixture"
