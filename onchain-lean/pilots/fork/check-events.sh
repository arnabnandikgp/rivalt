#!/usr/bin/env bash
# Run after building the reviewed compiler and both baseline artifact sets.
set -euo pipefail
if [[ $# != 3 ]]; then echo "usage: $0 COMPILER_DIR PILOT_ELF_DIR RUST_ELF_DIR" >&2; exit 2; fi
here=$(cd "$(dirname "$0")" && pwd)
pilot=$(cd "$here/../.." && pwd)
compiler=$(cd "$1" && pwd)
artifacts=$(cd "$2" && pwd)
rust=$(cd "$3" && pwd)
test "$(cat "$compiler/lean-toolchain")" = "$(cat "$pilot/lean-toolchain")"
(cd "$artifacts" && shasum -a 256 -c "$pilot/pilots/elf.sha256")
test "$(shasum -a 256 "$pilot/Pilot/Custody.lean" | cut -d' ' -f1)" = \
  429cc936005887550adf9693ef0fc3d0ae70eb9df1d0a5248b14fa11cc323d7b
cd "$compiler"
echo "Compiler revision $(git rev-parse HEAD)"
lake build lean-svm cert-diagnostics LeanSVM.CPI LeanSVM.LogData
work=$(mktemp -d "$compiler/.lake/build/rivalt-events.XXXXXX")
echo "Results in $work"
mkdir "$work/Pilot"
cp "$here/Events.lean" "$work/Pilot/Events.lean"
cp "$pilot/Pilot/Terms.lean" "$work/Pilot/Terms.lean"
patch -s -F 0 -o "$work/Pilot/EventCustody.lean" "$pilot/Pilot/Custody.lean" "$here/Custody.patch"
export LEAN_PATH="$work:$compiler/.lake/build/lib/lean"
for mod in Terms Events EventCustody; do
  lean -DautoImplicit=false -DwarningAsError=true -R "$work" -o "$work/Pilot/$mod.olean" "$work/Pilot/$mod.lean"
done
# Reuse Lake's native dependencies when the link manifest has a separate
# driver object. Interpreting this compiler can take tens of minutes.
rsp="$compiler/.lake/build/bin/cert-diagnostics.rsp"
builder=(lean --run "$pilot/pilots/Build.lean")
if [[ -f "$rsp" ]] && head -1 "$rsp" | grep -Fq '/ir/CertDiagnostics.c.o.export"'; then
  cp "$pilot/pilots/Build.lean" "$work/Build.lean"
  lean -R "$work" -c "$work/Build.c" "$work/Build.lean"
  leanc -c "$work/Build.c" -o "$work/Build.o" -O2
  sed '1d' "$rsp" > "$work/native.rsp"
  leanc -o "$work/emit" "$work/Build.o" "@$work/native.rsp"
  builder=("$work/emit")
fi
rc=0
"${builder[@]}" EventCustody "$work/EventCustody.so" > "$work/build.log" 2>&1 || rc=$?
if [[ -f "$work/emit" ]]; then rm "$work/emit"; fi
cat "$work/build.log"
test "$rc" = 1
grep -Fq 'Strict lowering certification failed for Pilot.EventCustody.entry' "$work/build.log"
(cd "$work" && shasum -a 256 -c "$here/event.sha256")
# Recompile with the compatibility checks and compare the exact bytes.
rc=0
.lake/build/bin/cert-diagnostics Pilot.EventCustody Pilot.EventCustody.entry "$work/EventCustody.so" \
  > "$work/EventCustody.diagnostic" 2>&1 || rc=$?
cat "$work/EventCustody.diagnostic"
test "$rc" = 2
grep -Fxq 'ok supplied ELF' "$work/EventCustody.diagnostic"
diag="$work/EventCustody.diagnostic"
test "$(grep -c '^rejected lowering ' "$diag")" = 16
test "$(grep -Fc 'syscall=sol_memcpy_ shape=true abi=false' "$diag")" = 14
test "$(grep -Fc 'syscall=sol_log_data shape=true abi=false' "$diag")" = 2
test "$(grep -c '^unsupported ' "$diag")" = 18
test "$(grep -c '^unsupported sol_invoke_signed_c ' "$diag")" = 2
test "$(grep -c '^unsupported sol_memcpy_ ' "$diag")" = 14
test "$(grep -c '^unsupported sol_log_data ' "$diag")" = 2
cp "$artifacts/Quotes.so" "$artifacts/Select.so" "$work/"
cd "$pilot/.."
node --import tsx tests/rpc-contract/lean-pilots.ts "$rust" "$work" --require-event-parity
