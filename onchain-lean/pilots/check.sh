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
strict_passes=0
for pilot in Custody Quotes Select; do
  mod=Pilot.$pilot
  elf="$out/$pilot.so"
  build="$out/$pilot.build.log"
  proof="$out/$pilot.proof.log"
  replay="Strict lowering certification failed for $mod.entry: replayed lowering certificate rejected"
  if lake env lean --run pilots/Build.lean "$pilot" "$elf" >"$build" 2>&1; then
    grep -Fq "$mod.entry strict validation passed" "$build"
    strict_passes=$((strict_passes + 1))
  else
    rc=$?
    if [[ "$rc" != 1 || "$pilot" != Quotes ]] || ! grep -Fxq "uncaught exception: [lean-svm] $replay" "$build"; then
      cat "$build"
      exit 1
    fi
  fi
  cat "$build"
  test -s "$elf"
  if lake env "$cli" certify "$mod" "$mod.entry" --so "$elf" --kernel-proof --jobs 2 >"$proof" 2>&1; then
    tail -n 4 "$proof"
    hash=$(python3 -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$elf")
    grep -Eq "^kernel-proof PASS: LsvmKernelCert_[0-9a-f]+\.certifiedElf_so for \.so SHA-256 $hash$" "$proof"
  else
    rc=$?
    tail -n 12 "$proof"
    [[ "$rc" == 1 ]] || exit "$rc"
    # A new compiler behavior, timeout or harness error needs review.
    case "$pilot" in
      Custody) grep -Fxq "kernel-proof FAIL ($mod.entry): unsupported syscall: the certificate covers set_return_data, sha256, the program-address calls, log_64, clock and rent only" "$proof" ;;
      Quotes) grep -Fxq "certify error ($mod.entry): [lean-svm] $replay" "$proof" ;;
      Select) grep -Fxq "kernel-proof FAIL ($mod.entry): renderCursorCertModule: a load or store of a buffer is not shown to stay off the stack cell" "$proof" ;;
      *) exit 1 ;;
    esac
    if [[ "$pilot" != Quotes ]]; then
      grep -Fxq "  read-bounds  : NOT CERTIFIED (checkDataLenBounds found no certificate)" "$proof"
    fi
    echo "$pilot kernel certificate BLOCKED"
    blocked=$((blocked + 1))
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
echo "Strict validation $strict_passes/3. Kernel certificates $((3 - blocked))/3."
if [[ "$mode" == --require-certified ]]; then
  (( blocked == 0 && strict_passes == 3 )) || exit 1
else
  # This job must reproduce the exact negative observations. Even a newly
  # successful certificate needs its statement and assumptions reviewed.
  (( blocked == 3 && strict_passes == 2 )) || exit 1
  echo "::warning::Binary verification BLOCKED. All three pilot certificates remain open."
fi
