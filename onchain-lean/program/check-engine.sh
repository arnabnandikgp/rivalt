#!/usr/bin/env bash
# Rebuild the schema-7 programs. Keep each --kernel failure visible.
set -euo pipefail
proofs_only=false
if [[ ${2:-} == --proofs-only && $# == 2 ]]; then
  proofs_only=true
elif [[ $# -lt 2 || $# -gt 3 || ${2:-} == --* || (${3:-} != "" && ${3:-} != --kernel) ]]; then
  echo "usage: $0 COMPILER_DIR --proofs-only" >&2
  echo "usage: $0 COMPILER_DIR RUST_ELF_DIR [--kernel]" >&2
  exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
compiler=$(cd "$1" && pwd)
if ! "$proofs_only"; then rust=$(cd "$2" && pwd); fi
revision=bfc8ff5a86e70d213cff3ab14616caa3e2f3a825
cd "$compiler"
test "$(git rev-parse HEAD)" = "$revision"
test -z "$(git status --porcelain --untracked-files=all)"
test "$(cat lean-toolchain)" = "$(cat "$root/onchain-lean/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
targets=(LeanSVM.Verify.Layout LeanSVM.CPI LeanSVM.LogData LeanSVM.Verify.MemBytes
         LeanSVM.Verify.Cpi LeanSVM.Verify.CpiInvokeAuto LeanSVM.Verify.FourSeedTable
         LeanSVM.Verify.ConstructiveCpiFwd LeanSVM.Verify.Specs)
if ! "$proofs_only"; then targets+=(lean-svm cert-diagnostics); fi
lake build "${targets[@]}"
cd "$root"
(cd onchain-lean && lake build --wfail Venue)
mkdir -p .local
out=$(mktemp -d "$root/.local/phase2-engine.XXXXXX")
echo "Engine replay at $out"
bin="$compiler/.lake/build/bin"
build_path="$out:$root/onchain-lean/.lake/build/lib/lean:$compiler/.lake/build/lib/lean"
(
  export LEAN_PATH="$build_path"
  LEAN_NUM_THREADS=1 python3 -B "$here/build_proofs.py" --jobs "${PROGRAM_JOBS:-1}" "$out"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" "$here/CheckOwner.lean"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" "$here/Statements.lean" >"$out/statements.txt"
  diff -u "$here/statements.txt" "$out/statements.txt"
  python3 -B "$root/onchain-lean/audit/test_producer.py"
  leanchecker --fresh ProgramProofs
)
if "$proofs_only"; then
  echo "Source audit and fresh replay passed. No binaries or signed transactions checked."
  exit 0
fi
(
  export LEAN_PATH="$build_path"
  "$bin/lean-svm" build OwnerWire Program.OwnerWire.entry --certify -o "$out/owner.so"
  "$bin/lean-svm" build GovernWire Program.GovernWire.entry --certify -o "$out/govern.so"
  "$bin/lean-svm" build CreateWire Program.CreateWire.entry --certify -o "$out/create.so"
  "$bin/lean-svm" build RegisterWire Program.RegisterWire.entry --certify -o "$out/register.so"
  "$bin/lean-svm" build ObserveSetup Program.ObserveSetup.entry --certify -o "$out/observe.so"
  "$bin/lean-svm" build ActivateWire Program.ActivateWire.entry --certify -o "$out/activate.so"
  "$bin/lean-svm" build FundWire Program.FundWire.entry --certify -o "$out/fund.so"
  "$bin/lean-svm" build CashSigned Program.CashSigned.entry --certify -o "$out/cash.so"
  "$bin/lean-svm" build ReleaseSigned Program.ReleaseSigned.entry --certify -o "$out/release.so"
  "$bin/lean-svm" build MakerInit Program.MakerInit.entry --certify -o "$out/book.so"
  "$bin/lean-svm" build MakerPublish Program.MakerPublish.entry --certify -o "$out/publish.so"
  "$bin/lean-svm" build MakerQuote Program.MakerQuote.entry --certify -o "$out/quote.so"
  "$bin/lean-svm" build MakerExit Program.MakerExit.entry --certify -o "$out/exit.so"
  "$bin/lean-svm" build BudgetOpen Program.BudgetOpen.entry --certify -o "$out/BudgetOpen.so"
  "$bin/lean-svm" build BudgetChange Program.BudgetChange.entry --certify -o "$out/BudgetChange.so"
  "$bin/lean-svm" build BackstopExit Program.BackstopExit.entry --certify -o "$out/backstop_exit.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/budget_change.sha256" "$here/../audit/backstop_exit.sha256")
  "$bin/lean-svm" build ResumeIsolated Program.ResumeIsolated.entry --certify -o "$out/resume_isolated.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/resume_isolated.sha256")
  "$bin/lean-svm" build BackstopRegister Program.BackstopRegister.entry --certify -o "$out/BackstopRegister.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/backstop_register.sha256")
  "$bin/lean-svm" build BackstopRelease Program.BackstopRelease.entry --certify -o "$out/backstop_release.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/backstop_release.sha256")
  "$bin/lean-svm" build TopUpInsurance Program.TopUpInsurance.entry --certify -o "$out/top_up_insurance.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/top_up_insurance.sha256")
  "$bin/lean-svm" build SweepFees Program.SweepFees.entry --certify -o "$out/SweepFees.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/sweep_fees.sha256")
  "$bin/lean-svm" build AdlPermit Program.AdlPermit.entry --certify -o "$out/adl_permit.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/adl_permit.sha256")
  "$bin/lean-svm" build FlatDefault Program.FlatDefault.entry --certify -o "$out/FlatDefault.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/flat_default.sha256")
  "$bin/lean-svm" build DefaultPending Program.DefaultPending.entry --certify -o "$out/default_pending.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/default_pending.sha256")
  "$bin/lean-svm" build DefaultRecovery Program.DefaultRecovery.entry --certify -o "$out/default_recovery.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/default_recovery.sha256")
  "$bin/lean-svm" build ReceiptFinal Program.ReceiptFinal.entry --certify -o "$out/ReceiptFinal.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/receipt_final.sha256")
  "$bin/lean-svm" build ReceiptMaterial Program.ReceiptMaterial.entry --certify -o "$out/ReceiptMaterial.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/receipt_material.sha256")
  "$bin/lean-svm" build CohortClose Program.CohortClose.entry --certify -o "$out/CohortClose.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/cohort_close.sha256")
  "$bin/lean-svm" build MarketReserves Program.MarketReserves.entry --certify -o "$out/market-reserves.so"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here/../audit" \
    -o "$out/market_reserves_caller.olean" "$here/../audit/market_reserves_caller.lean"
  "$bin/lean-svm" build market_reserves_caller MarketReservesCaller.entry --certify -o "$out/market-reserves-caller.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/market_reserves.sha256")
  "$bin/lean-svm" build JournalOpen Program.JournalOpen.entry --certify -o "$out/journal_open.so"
  "$bin/lean-svm" build FeeOpen Program.FeeOpen.entry --certify -o "$out/fee-open.so"
  "$bin/lean-svm" build PrefundFee Program.PrefundFee.entry --certify -o "$out/prefund.so"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here/../audit" \
    -o "$out/fee_open_caller.olean" "$here/../audit/fee_open_caller.lean"
  "$bin/lean-svm" build fee_open_caller FeeOpenCaller.entry --certify -o "$out/fee-open-caller.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/budget_open.sha256" "$here/../audit/journal_open.sha256" \
    "$here/../audit/fee_open.sha256" "$here/../audit/prefund.sha256")
  "$bin/lean-svm" build FirmPublish Program.FirmPublish.entry --certify -o "$out/replace.so"
  "$bin/lean-svm" build FirmEnroll Program.FirmEnroll.entry --certify -o "$out/enroll.so"
  "$bin/lean-svm" build LaneEnd Program.LaneEnd.entry --certify -o "$out/lane.so"
  "$bin/lean-svm" build LaneStart Program.LaneStart.entry --certify -o "$out/opening.so"
  "$bin/lean-svm" build LaneControl Program.LaneControl.entry --certify -o "$out/control.so"
  "$bin/lean-svm" build LaneCash Program.LaneCash.entry --certify -o "$out/adjust.so"
  "$bin/lean-svm" build ProducerEnroll Program.ProducerEnroll.entry --certify -o "$out/producer.so"
  "$bin/lean-svm" build FirmChange Program.FirmChange.entry --certify -o "$out/firm.so"
  "$bin/lean-svm" build MakerManage Program.MakerManage.entry --certify -o "$out/manage.so"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here/../audit" -o "$out/ManageFixture.olean" "$here/../audit/ManageFixture.lean"
  "$bin/lean-svm" build ManageFixture ManageFixture.entry --certify -o "$out/caller.so"
  # F074 is a pinned diagnostic. The two explicitly scoped test programs never
  # substitute for an entry that reads invocation depth at runtime.
  lean -DautoImplicit=false -DwarningAsError=true --run "$here/../audit/OrderRuntime.lean"
  for mod in OrderCaller OrderDepth StartCaller StartDepth PackedCaller PackedDepth PlacementCaller PlacementDepth; do
    lean -DautoImplicit=false -DwarningAsError=true -R "$here/../audit" -o "$out/$mod.olean" "$here/../audit/$mod.lean"
  done
  "$bin/lean-svm" build OrderCaller OrderCaller.entry --certify -o "$out/order-caller.so"
  "$bin/lean-svm" build OrderDepth OrderDepth.direct --certify -o "$out/order-direct.so"
  "$bin/lean-svm" build OrderDepth OrderDepth.nested --certify -o "$out/order-nested.so"
  "$bin/lean-svm" build StartCaller StartCaller.entry --certify -o "$out/start-caller.so"
  "$bin/lean-svm" build StartDepth StartDepth.direct --certify -o "$out/start-direct.so"
  "$bin/lean-svm" build StartDepth StartDepth.nested --certify -o "$out/start-nested.so"
  "$bin/lean-svm" build PackedCaller PackedCaller.entry --certify -o "$out/packed-caller.so"
  "$bin/lean-svm" build PackedDepth PackedDepth.direct --certify -o "$out/packed-direct.so"
  "$bin/lean-svm" build PackedDepth PackedDepth.nested --certify -o "$out/packed-nested.so"
  "$bin/lean-svm" build PlacementCaller PlacementCaller.entry --certify -o "$out/place-caller.so"
  "$bin/lean-svm" build PlacementDepth PlacementDepth.direct --certify -o "$out/place-direct.so"
  "$bin/lean-svm" build PlacementDepth PlacementDepth.nested --certify -o "$out/place-nested.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/place-depth.sha256")
  for policy in entry corrected; do
    "$bin/lean-svm" build CancelEntry "Program.CancelEntry.$policy" --certify -o "$out/$policy.so"
  done
  (cd "$out" && shasum -a 256 -c "$here/../audit/cancel.sha256")
  "$bin/lean-svm" build PlacementLocal Program.PlacementLocal.direct --certify -o "$out/flat-direct.so"
  "$bin/lean-svm" build PlacementLocal Program.PlacementLocal.active --certify -o "$out/active-direct.so"
  "$bin/lean-svm" build PlacementLocal Program.PlacementLocal.indexed --certify -o "$out/indexed.so"
  "$bin/lean-svm" build PlacementLocal Program.PlacementLocal.portfolio --certify -o "$out/portfolio.so"
  (cd "$out" && shasum -a 256 -c "$here/../audit/flat-direct.sha256" "$here/../audit/active-direct.sha256" "$here/../audit/indexed.sha256" "$here/../audit/portfolio.sha256")
  (cd "$out" && shasum -a 256 -c "$here/../audit/order-depth.sha256" "$here/../audit/start-depth.sha256" "$here/../audit/packed-depth.sha256")
  (cd "$out" && shasum -a 256 -c "$here/manage.sha256" "$here/firm.sha256" "$here/replace.sha256" "$here/enroll.sha256" "$here/lane.sha256" "$here/producer.sha256" "$here/opening.sha256" "$here/control.sha256" "$here/adjust.sha256" "$here/exit.sha256" "$here/book.sha256" "$here/publish.sha256" "$here/quote.sha256" "$here/owner.sha256" "$here/govern.sha256" "$here/create.sha256" "$here/register.sha256" "$here/observe.sha256" "$here/activate.sha256" "$here/fund.sha256" "$here/cash.sha256" "$here/release.sha256")
)
node --import tsx tests/rpc-contract/lean-budget-open.ts "$rust" "$out" \
  | LEAN_PATH="$build_path" python3 -B onchain-lean/audit/budget_open.py | tee "$out/budget-open.log"
node --import tsx tests/rpc-contract/lean-budget-change.ts "$rust" "$out" \
  | LEAN_PATH="$build_path" python3 -B onchain-lean/audit/budget_change.py | tee "$out/budget-change.log"
for suite in journal_open fee_open prefund backstop_exit market_reserves resume_isolated backstop_register backstop_release top_up_insurance sweep_fees adl_permit flat_default default_pending default_recovery receipt_final receipt_material cohort_close; do
  LEAN_PATH="$build_path" python3 -B "onchain-lean/audit/$suite.py" "$rust" "$out" | tee "$out/$suite.log"
done
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/resting_amounts.py | tee "$out/resting-amounts.log"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/orders.py "$rust" "$out" | tee "$out/orders.log"
# The F028 Rust control has a separate pin and checkout. A missing
# control does not change which program is compared to the main pin.
cancel_args=("$rust" --lean "$out/entry.so")
if [[ -n ${RIVALT_CANCEL_CORRECTION:-} ]]; then
  cancel_args+=(--correction "$RIVALT_CANCEL_CORRECTION" --lean-corrected "$out/corrected.so")
fi
python3 -B onchain-lean/audit/cancel_replay.py "${cancel_args[@]}" | tee "$out/cancel-paired.tsv"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/placements.py "$rust" "$out/flat-direct.so" \
  --cases "$out/placement-cases.tsv" | tee "$out/placements.log"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/placements.py "$rust" "$out/active-direct.so" \
  --active --cases "$out/active-cases.tsv" | tee "$out/active-placements.log"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/indexed_placements.py "$rust" "$out/indexed.so" \
  --cases "$out/indexed-cases.tsv" | tee "$out/indexed-placements.log"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/indexed_placements.py --portfolio "$rust" "$out/portfolio.so" \
  --cases "$out/portfolio-cases.tsv" | tee "$out/portfolio-placements.log"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/indexed_placements.py --entry "$rust" "$out/place-direct.so" \
  --cases "$out/place-cases.tsv" | tee "$out/place-placements.log"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/makers.py "$rust" "$out/publish.so" "$out/book.so" "$out/quote.so" "$out/manage.so" "$out/caller.so" | tee "$out/makers.log"
LEAN_PATH="$build_path" python3 -B onchain-lean/audit/capital.py "$rust" "$out/exit.so" "$out/firm.so" "$out/replace.so" "$out/enroll.so" "$out/lane.so" "$out/producer.so" "$out/opening.so" "$out/control.so" "$out/adjust.so" --cases "$out/capital-cases.tsv" | tee "$out/capital.log"
python3 -B onchain-lean/audit/engine.py "$rust" "$out/owner.so" | tee "$out/signed.log"
node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" "$out/cash.so" --cash-layouts \
  | tee "$out/cash-layouts.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/release.so" --release-layouts \
  | tee "$out/release-layouts.log"
node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" --pairs \
  | tee "$out/pairs.log"
node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" --retirements \
  | tee "$out/retirements.log"
node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" --owner-counts \
  | tee "$out/owner-counts.log"
node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" --owner-layouts \
  | tee "$out/owner-layouts.log"
node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" --children \
  | tee "$out/children.log"
for suite in child-suffix child-extra child-layouts movement-arguments transfer-layouts attachment-layouts; do
  node --import tsx tests/rpc-contract/lean-cash.ts "$rust/rivalt_v03_clearing.so" "$out/owner.so" "--$suite" \
    | tee "$out/$suite.log"
done
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/govern.so" --governance \
  | tee "$out/governance.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/govern.so" --governance-prefixes \
  | tee "$out/governance-prefixes.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/govern.so" --governance-layouts \
  | tee "$out/governance-layouts.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/govern.so" \
  --revisions "$out/observe.so" "$out/activate.so" | tee "$out/revisions.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/activate.so" --activation \
  | tee "$out/activation.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/activate.so" --activation-layouts \
  | tee "$out/activation-layouts.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/observe.so" --refresh \
  | tee "$out/refresh.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/observe.so" --refresh-layouts \
  | tee "$out/refresh-layouts.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/observe.so" --setup-layouts \
  | tee "$out/setup-layouts.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/observe.so" \
  --closing "$out/fund.so" | tee "$out/closing.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/fund.so" --samples \
  | tee "$out/samples.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/create.so" --creation-layouts \
  | tee "$out/creation-layouts.log"
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/register.so" --registry-layouts \
  | tee "$out/registry-layouts.log"
for suite in funding-layouts funding-codes; do
  node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/fund.so" "--$suite" \
    | tee "$out/$suite.log"
done
node --import tsx tests/rpc-contract/lean-admin.ts "$rust/rivalt_v03_clearing.so" "$out/observe.so" \
  --epochs "$out/fund.so" | tee "$out/epochs.log"
if [[ ${3:-} == --kernel ]]; then
  cd "$compiler"
  export LEAN_PATH="$build_path"
  failed=0
  for mod in OwnerWire GovernWire CreateWire RegisterWire ObserveSetup ActivateWire FundWire CashSigned ReleaseSigned MakerPublish MakerInit MakerQuote MakerExit FirmChange FirmPublish FirmEnroll LaneEnd LaneStart LaneControl LaneCash ProducerEnroll MakerManage; do
    name=$(printf '%s' "$mod" | tr '[:upper:]' '[:lower:]')
    if [[ $mod == OwnerWire ]]; then name=owner; fi
    if [[ $mod == GovernWire ]]; then name=govern; fi
    if [[ $mod == ObserveSetup ]]; then name=observe; fi
    if [[ $mod == ActivateWire ]]; then name=activate; fi
    if [[ $mod == CreateWire ]]; then name=create; fi
    if [[ $mod == RegisterWire ]]; then name=register; fi
    if [[ $mod == FundWire ]]; then name=fund; fi
    if [[ $mod == CashSigned ]]; then name=cash; fi
    if [[ $mod == ReleaseSigned ]]; then name=release; fi
    if [[ $mod == MakerInit ]]; then name=book; fi
    if [[ $mod == MakerPublish ]]; then name=publish; fi
    if [[ $mod == MakerQuote ]]; then name=quote; fi
    if [[ $mod == MakerExit ]]; then name=exit; fi
    if [[ $mod == FirmChange ]]; then name=firm; fi
    if [[ $mod == FirmPublish ]]; then name=replace; fi
    if [[ $mod == FirmEnroll ]]; then name=enroll; fi
    if [[ $mod == LaneEnd ]]; then name=lane; fi
    if [[ $mod == LaneStart ]]; then name=opening; fi
    if [[ $mod == LaneControl ]]; then name=control; fi
    if [[ $mod == LaneCash ]]; then name=adjust; fi
    if [[ $mod == ProducerEnroll ]]; then name=producer; fi
    if [[ $mod == MakerManage ]]; then name=manage; fi
    "$bin/cert-diagnostics" "$mod" "Program.$mod.entry" "$out/$name.so" \
      >"$out/$name.diag" 2>&1 || failed=1
    "$bin/lean-svm" certify "$mod" "Program.$mod.entry" --so "$out/$name.so" --kernel-proof \
      --jobs "${LEAN_NUM_THREADS:-1}" >"$out/$name.kernel" 2>&1 || failed=1
    tail -6 "$out/$name.kernel"
  done
  "$bin/cert-diagnostics" PlacementLocal Program.PlacementLocal.direct "$out/flat-direct.so" \
    >"$out/flat-direct.diag" 2>&1 || failed=1
  "$bin/lean-svm" certify PlacementLocal Program.PlacementLocal.direct --so "$out/flat-direct.so" --kernel-proof \
    --jobs "${LEAN_NUM_THREADS:-1}" >"$out/flat-direct.kernel" 2>&1 || failed=1
  tail -6 "$out/flat-direct.kernel"
  "$bin/cert-diagnostics" PlacementLocal Program.PlacementLocal.active "$out/active-direct.so" \
    >"$out/active-direct.diag" 2>&1 || failed=1
  "$bin/lean-svm" certify PlacementLocal Program.PlacementLocal.active --so "$out/active-direct.so" --kernel-proof \
    --jobs "${LEAN_NUM_THREADS:-1}" >"$out/active-direct.kernel" 2>&1 || failed=1
  tail -6 "$out/active-direct.kernel"
  "$bin/cert-diagnostics" PlacementLocal Program.PlacementLocal.indexed "$out/indexed.so" \
    >"$out/indexed.diag" 2>&1 || failed=1
  "$bin/lean-svm" certify PlacementLocal Program.PlacementLocal.indexed --so "$out/indexed.so" --kernel-proof \
    --jobs "${LEAN_NUM_THREADS:-1}" >"$out/indexed.kernel" 2>&1 || failed=1
  tail -6 "$out/indexed.kernel"
  "$bin/cert-diagnostics" PlacementLocal Program.PlacementLocal.portfolio "$out/portfolio.so" \
    >"$out/portfolio.diag" 2>&1 || failed=1
  "$bin/lean-svm" certify PlacementLocal Program.PlacementLocal.portfolio --so "$out/portfolio.so" --kernel-proof \
    --jobs "${LEAN_NUM_THREADS:-1}" >"$out/portfolio.kernel" 2>&1 || failed=1
  tail -6 "$out/portfolio.kernel"
  for name in order-direct order-nested order-caller start-direct start-nested start-caller packed-direct packed-nested packed-caller \
    place-direct place-nested place-caller; do
    fixture=Order
    if [[ $name == start-* ]]; then fixture=Start; fi
    if [[ $name == packed-* ]]; then fixture=Packed; fi
    if [[ $name == place-* ]]; then fixture=Placement; fi
    mod="${fixture}Depth"
    fn=${name#*-}
    if [[ $fn == caller ]]; then mod="${fixture}Caller"; fn=entry; fi
    "$bin/cert-diagnostics" "$mod" "$mod.$fn" "$out/$name.so" >"$out/$name.diag" 2>&1 || failed=1
    "$bin/lean-svm" certify "$mod" "$mod.$fn" --so "$out/$name.so" --kernel-proof \
      --jobs "${LEAN_NUM_THREADS:-1}" >"$out/$name.kernel" 2>&1 || failed=1
    tail -6 "$out/$name.kernel"
  done
  for policy in entry corrected; do
    "$bin/lean-svm" certify CancelEntry "Program.CancelEntry.$policy" --so "$out/$policy.so" --kernel-proof \
      --jobs "${LEAN_NUM_THREADS:-1}" >"$out/cancel-$policy.kernel" 2>&1 || failed=1
    tail -6 "$out/cancel-$policy.kernel"
  done
  while read -r mod fn name; do
    "$bin/lean-svm" certify "$mod" "$fn" --so "$out/$name.so" --kernel-proof \
      --jobs "${LEAN_NUM_THREADS:-1}" >"$out/$name.kernel" 2>&1 || failed=1
    tail -6 "$out/$name.kernel"
  done <<'RECOVERY'
BudgetOpen Program.BudgetOpen.entry BudgetOpen
BudgetChange Program.BudgetChange.entry BudgetChange
BackstopExit Program.BackstopExit.entry backstop_exit
ResumeIsolated Program.ResumeIsolated.entry resume_isolated
BackstopRegister Program.BackstopRegister.entry BackstopRegister
BackstopRelease Program.BackstopRelease.entry backstop_release
TopUpInsurance Program.TopUpInsurance.entry top_up_insurance
SweepFees Program.SweepFees.entry SweepFees
AdlPermit Program.AdlPermit.entry adl_permit
FlatDefault Program.FlatDefault.entry FlatDefault
DefaultPending Program.DefaultPending.entry default_pending
DefaultRecovery Program.DefaultRecovery.entry default_recovery
ReceiptFinal Program.ReceiptFinal.entry ReceiptFinal
ReceiptMaterial Program.ReceiptMaterial.entry ReceiptMaterial
CohortClose Program.CohortClose.entry CohortClose
MarketReserves Program.MarketReserves.entry market-reserves
market_reserves_caller MarketReservesCaller.entry market-reserves-caller
JournalOpen Program.JournalOpen.entry journal_open
FeeOpen Program.FeeOpen.entry fee-open
PrefundFee Program.PrefundFee.entry prefund
fee_open_caller FeeOpenCaller.entry fee-open-caller
RECOVERY
  exit "$failed"
fi
