#!/usr/bin/env bash
# Compare a separately built lean-svm revision against the signed pilot ELFs.
# This never updates lake-manifest.json or installs a new default compiler.
set -euo pipefail
pilot=$(cd "$(dirname "$0")/.." && pwd)
if [[ $# != 2 ]]; then echo "usage: $0 COMPILER_DIR PILOT_ELF_DIR" >&2; exit 2; fi
compiler=$(cd "$1" && pwd)
artifacts=$(cd "$2" && pwd)
test "$(cat "$compiler/lean-toolchain")" = "$(cat "$pilot/lean-toolchain")"
(cd "$artifacts" && shasum -a 256 -c "$pilot/pilots/elf.sha256")
cd "$compiler"
revision=$(git rev-parse HEAD)
echo "Compiler revision $revision"
clean() {
  [[ "$(git rev-parse HEAD)" == "$revision" ]] && [[ -z "$(git status --porcelain --untracked-files=all -- LeanSVM Examples Tests CertDiagnostics.lean Main.lean lakefile.toml lean-toolchain)" ]] ||
    { echo "Compiler checkout changed or is dirty" >&2; exit 1; }
}
clean
lake build lean-svm cert-diagnostics LeanSVM.CPI LeanSVM.Compiler.MeaningTcb LeanSVM.Svm.ElfStepBridge \
  LeanSVM.Verify.FourSeedTable LeanSVM.Verify.CheckedTransfer LeanSVM.Verify.ReplyCheck
work=$(mktemp -d "$compiler/.lake/build/rivalt-probe.XXXXXX")
echo "Results in $work"
mkdir "$work/Pilot"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
for mod in Terms Custody Select Quotes Proofs; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$pilot" -o "$work/Pilot/$mod.olean" "$pilot/Pilot/$mod.lean"
done
lean -DwarningAsError=true "$pilot/pilots/Check.lean"
lean -DwarningAsError=true "$pilot/pilots/fork/Boundaries.lean"
count=0
# Check the two call sites first so the observations survive an interrupted
# large selector replay. Never count an interrupted proof as a refusal.
for mod in Quotes Custody Select; do
  program=Pilot.$mod
  elf="$artifacts/$mod.so"
  diag="$work/$mod.diagnostic"
  log="$work/$mod.kernel"
  rc=0
  .lake/build/bin/cert-diagnostics "$program" "$program.entry" "$elf" > "$diag" 2>&1 || rc=$?
  cat "$diag"
  [[ "$rc" == 0 || "$rc" == 2 ]] || exit "$rc"
  grep -Fxq 'ok supplied ELF' "$diag"
  # Obtain the compiler's own verdict even when the diagnostic found a blocker.
  if .lake/build/bin/lean-svm certify "$program" "$program.entry" --so "$elf" --kernel-proof --jobs 1 >"$log" 2>&1; then
    hash=$(shasum -a 256 "$elf" | cut -d' ' -f1)
    grep -Eq "^kernel-proof PASS: LsvmKernelCert_[0-9a-f]+\.certifiedElf_so for \.so SHA-256 $hash$" "$log"
    grep -Eq "^kernel-outputs PASS: LsvmKernelCert_[0-9a-f]+\.certifiedOutputs_so for \.so SHA-256 $hash$" "$log"
    count=$((count+1))
  else
    rc=$?
    # Only expected refusals count as completed observations. A generated
    # proof rejected by Lean may indicate a broken build or a new obligation.
    [[ $rc == 1 ]] && grep -Fq \
      -e "kernel-proof FAIL ($program.entry): unsupported syscall:" \
      -e "kernel-proof FAIL ($program.entry): renderCursorCertModule: a load or store" \
      -e "certify error ($program.entry): [lean-svm] Strict lowering certification failed" "$log" ||
      { tail -20 "$log"; exit 1; }
  fi
  tail -6 "$log"
done
clean
echo "$count/3 pilot certificates checked"
# Exit 3 is exclusively a completed comparison with missing certificates.
[[ $count == 3 ]] || exit 3
