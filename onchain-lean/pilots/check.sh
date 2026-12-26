#!/usr/bin/env bash
# Requires audit/compiler.sh to have prepared the pinned native compiler.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-}
[[ "$mode" == --observe || "$mode" == --require-certified ]] || {
  echo "Choose --observe or --require-certified" >&2
  exit 2
}
python3 -B audit/inventory.py
cli=.lake/packages/lean-svm/.lake/build/bin/lean-svm
test -x "$cli" || { echo "Run bash onchain-lean/audit/compiler.sh first" >&2; exit 2; }
lake build Pilot
lake env lean -DwarningAsError=true pilots/Check.lean
lake env leanchecker --fresh Pilot.Proofs
out=.lake/build/rivalt-pilots
mkdir -p "$out"
blocked=0
for pilot in Custody Quotes Select; do
  mod=Pilot.$pilot
  elf="$out/$pilot.so"
  build="$out/$pilot.build.log"
  proof="$out/$pilot.proof.log"
  replay="Strict lowering certification failed for $mod.entry: replayed lowering certificate rejected"
  if lake env lean --run pilots/Build.lean "$pilot" "$elf" >"$build" 2>&1; then
    grep -Fq "$mod.entry strict validation passed" "$build"
  else
    if [[ "$pilot" != Quotes ]] || ! grep -Fq "$replay" "$build"; then
      cat "$build"
      exit 1
    fi
    blocked=1
  fi
  cat "$build"
  test -s "$elf"
  if lake env "$cli" certify "$mod" "$mod.entry" --so "$elf" --kernel-proof --jobs 2 >"$proof" 2>&1; then
    tail -n 4 "$proof"
    hash=$(python3 -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$elf")
    grep -Eq "^kernel-proof PASS: LsvmKernelCert_[0-9a-f]+\.certifiedElf_so for \.so SHA-256 $hash$" "$proof"
  else
    tail -n 12 "$proof"
    # A new compiler behavior, timeout or harness error needs review.
    case "$pilot" in
      Custody) grep -Fq "kernel-proof FAIL ($mod.entry): unsupported syscall:" "$proof" ;;
      Quotes) grep -Fq "$replay" "$proof" ;;
      *) exit 1 ;;
    esac
    echo "$pilot kernel certificate BLOCKED"
    blocked=1
  fi
done
python3 -c 'from pathlib import Path
import hashlib, sys
lines = Path("pilots/elf.sha256").read_text().splitlines()
if sorted(line.split()[1] for line in lines) != ["Custody.so", "Quotes.so", "Select.so"]:
    sys.exit("Pilot manifest incomplete")
for line in lines:
    expected, name = line.split()
    if hashlib.sha256((Path(sys.argv[1])/name).read_bytes()).hexdigest() != expected:
        sys.exit("Different pilot bytes: " + name)' "$out"
if (( blocked )); then
  echo "Binary verification BLOCKED. Observation only."
  [[ "$mode" == --observe ]] || exit 1
fi
