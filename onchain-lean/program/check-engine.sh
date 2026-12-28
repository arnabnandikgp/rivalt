#!/usr/bin/env bash
# Rebuild the schema-7 programs. Keep each --kernel failure visible.
set -euo pipefail
if [[ $# -lt 2 || $# -gt 3 || (${3:-} != "" && ${3:-} != --kernel) ]]; then
  echo "usage: $0 COMPILER_DIR RUST_ELF_DIR [--kernel]" >&2
  exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
compiler=$(cd "$1" && pwd)
rust=$(cd "$2" && pwd)
revision=bfc8ff5a86e70d213cff3ab14616caa3e2f3a825
cd "$compiler"
test "$(git rev-parse HEAD)" = "$revision"
test -z "$(git status --porcelain --untracked-files=all)"
test "$(cat lean-toolchain)" = "$(cat "$root/onchain-lean/lean-toolchain")"
export LEAN_ABORT_ON_PANIC=1
lake build lean-svm cert-diagnostics LeanSVM.CPI LeanSVM.LogData LeanSVM.Verify.MemBytes LeanSVM.Verify.Cpi LeanSVM.Verify.CpiInvokeAuto LeanSVM.Verify.FourSeedTable LeanSVM.Verify.ConstructiveCpiFwd LeanSVM.Verify.Specs
cd "$root"
(cd onchain-lean && lake build --wfail Venue)
mkdir -p .local
out=$(mktemp -d "$root/.local/phase2-engine.XXXXXX")
echo "Engine replay at $out"
bin="$compiler/.lake/build/bin"
build_path="$out:$root/onchain-lean/.lake/build/lib/lean:$compiler/.lake/build/lib/lean"
(
  export LEAN_PATH="$build_path"
  for mod in Owner OwnerProof OwnerDelegate Govern GovernProof GovernCopy GovernRevision \
    GovernRole OwnerBytes OwnerScan OwnerFresh OwnerIndex OwnerContext \
    OwnerEntry OwnerImage OwnerScratch Output OwnerOutput \
    AccountImage Address OwnerAdmission OwnerErrors OwnerEvents OwnerReceipt OwnerProfile \
    OwnerRead OwnerMargin OwnerPair StoreImage OwnerRetire OwnerClock OwnerGrant OwnerPairSpec \
    OwnerRoutes OwnerPosition OwnerDual OwnerClose OwnerThree OwnerTriple OwnerCloseSpec \
    EventBuffer OwnerEmit OwnerPay OwnerFlow OwnerMove OwnerSend \
    GovernRoute GovernInput GovernCheck GovernLookup GovernRoot GovernMarket GovernGate \
    GovernEdit GovernFive GovernAccess GovernRenew \
    GovernRisk GovernWords GovernWrites GovernReport GovernEmit GovernCommit \
    Create CreateRent CreateFresh CreateStore CreateFind CreateInvoke CreateBank \
    CreateProtocol CreateReceipt CreateSettle \
    CreateSingle CreateSignStore CreateSign CreateSigning \
    CreateMarginStore CreateMargin CreateMarginRead CreateMarginEntry \
    Register RegisterProof RegisterFlat \
    CreateLayoutStore CreateLayoutGuard CreateLayout CreateLayoutEntry \
    CreateGrantClock CreateGrantStore CreateGrant CreateGrantEntry \
    CreateIsoParent CreateIsoStore CreateIsoGuard CreateIso CreateIsoWrite CreateIsoEntry \
    CreateListGate CreateListStore CreateListHost CreateListBank CreateList CreateListWrite CreateListEntry \
    CreateDomainGate CreateDomainStore CreateDomainHost CreateDomainToken \
    CreateDomainLookup CreateDomainVault CreateDomainFlow \
    CreateDomainRoute CreateDomainWrite CreateDomainEntry \
    RegisterLookup RegisterGuard RegisterExec RegisterWrite \
    RegisterCross RegisterFrame RegisterCrossEntry \
    RegisterResidual RegisterResidualRoute RegisterResidualEntry \
    RegisterSlices RegisterShard RegisterPositionGuard \
    RegisterPositionWrite RegisterPosition \
    RegisterPositionPlace RegisterPositionEntry \
    RegisterNode RegisterRoot RegisterTree RegisterRootEntry \
    RegisterChild RegisterChildWrite RegisterChildEntry \
    RegisterPage RegisterPageWrite RegisterPageEmit \
    RegisterPageFinish RegisterPageRoute RegisterPageEntry \
    Observe ObserveProof ObserveRetain \
    ObserveMarket ObserveAccess ObserveRisk \
    ObserveRiskWrite ObserveRiskRoute ObserveRiskFinish ObserveRiskEntry \
    ObserveMakers ObserveTerms ObserveFundRecord \
    ObserveFundHost ObserveFundBank ObserveFundWrite \
    ObserveFundFinish ObserveFundRoute ObserveFundEntry \
    ObservePrice ObserveApprove ObserveFeed \
    ObserveProject ObserveWrite ObserveFields \
    ObserveEmit ObserveTime ObservePublish \
    ObserveRefresh ObserveMarkRoute ObserveMarkEntry \
    ObserveFundRead ObserveBoundary ObserveSaveMark \
    ObserveMarkFinish ObserveFundedEntry \
    Activate ActivateProof \
    ActivateBounds ActivateWindow ActivateOrdinary \
    ActivateWrite ActivateTransition ActivateShards \
    ActivateCounterKey ActivateCounter ActivateCounters \
    ActivateInsurance ActivateLaneKey ActivateLane \
    ActivateReserves ActivateAdmission ActivateRoute \
    ActivateInput ActivateEntry \
    Wide WideProof \
    WideValue WideMemory WideOperation WideRemainder \
    WideStep WideOctet WideScan WideDivide \
    Fund \
    FundDepth FundSpec FundDeviation FundScratch FundRate \
    FundLimits FundBook FundMinimum FundFields FundPremium \
    FundSigned FundInterval FundIntegral \
    FundWeight FundCoverage FundThrough \
    FundFresh FundContext FundReportInput \
    FundReportTime FundReportOrder FundReport \
    FundBuffer FundSampleEmit FundWrite FundSampleWrite \
    FundSampleData FundSampleHost FundSampleFrame FundSampleFinish \
    FundSampleSpace FundSampleStage FundSampleGuard \
    FundSampleCore FundSample FundSampleTransition \
    FundSnapshot FundLookup FundAccounts FundReporter \
    FundSampleAdmission FundSampleRoute FundConfig \
    FundSampleWire FundSampleClock \
    FundSampleInput FundSampleEntry \
    FundReason FundClip FundScale FundClipChoice \
    FundFactors FundIncrementCore FundIncrement \
    FundSettlement FundGrace FundDecision \
    FundFinalPlan FundFinalHost FundChunk \
    FundMarkCopy FundObservation FundDecisionData \
    FundDecisionWrite FundEpochContext FundEpoch \
    FundCarryWrite FundCarry FundReset \
    FundIndex FundRoll \
    FundRiskWrite FundRisk FundHeaderData FundHeader \
    FundEvent FundEventBody FundLedger \
    FundFinalizeWrite FundClose FundCloseInput \
    FundCloseStage FundFinish FundFinalAdmission \
    FundFinalRoute FundFinalWire \
    FundFinalInput FundFinalEntry \
    Collect CollectProof \
    CollectDigits CollectQuotient CollectCeiling \
    CollectBudget CollectAdmission \
    CollectMultiple CollectCoefficient \
    CollectLeg CollectMagnitudes CollectBounds \
    CollectPosition CollectAmounts CollectStores \
    CollectCredits CollectPending CollectNet \
    CollectSettle CollectRow CollectRates \
    CollectSerialized CollectWalk CollectConnect \
    CollectContribution CollectPortfolio CollectMark \
    CollectLoss CollectMargin CollectScratch \
    CollectLimits CollectAdvance CollectUpdate \
    CollectRowTotals CollectFold \
    CollectWindow CollectSelected CollectDirectory \
    CollectSearch CollectLookup CollectMask \
    CollectTracked Cash CashProof \
    CashPlan CashStore CashBump \
    CashCommit CashLedger CashEmit \
    CashFields CashOutput CashTail \
    CashToken CashPrincipal CashLedgerGate \
    CashVaultBuffer CashVaultGate CashAccountsRead \
    CashAdmission CashDecoded CashProjection CashRoute \
    CashPacket CashCall CashFlat \
    CashReload CashWitness \
    CashReturn CashEffects CashStage CashSPL \
    CashScalar CashHost CashSigner \
    CashSlices CashVaultSigner CashPay \
    CashPayout CashDirect \
    CollectCall CollectTable CollectView \
    CollectVisit CollectPath CollectMarket \
    CollectArrange CollectSequence CollectState \
    CollectRiskFind CollectSite CollectProgress \
    CollectSlot CollectGroup CollectRows \
    CollectOrder CollectPrefix CollectBlock \
    CollectPass CollectBudgetPass CollectCross \
    CollectReset CollectStamp CollectStart \
    CollectAllocate CollectBoot CollectBefore \
    CollectGate CollectHandoff \
    CollectCharge CollectDebit CollectDust CollectCost \
    CollectLedger CollectFunding CollectPool CollectPost \
    CollectPayment CollectQuote CollectEffect CollectCredit \
    CollectDistribution CollectBridge CollectCopy \
    CollectLog CollectEmit CollectLogLevel CollectLogFields \
    CollectPayload CollectLogSource CollectLogFrame CollectLogged \
    CollectApply CollectPayGroup CollectPayLoop \
    CollectShard CollectShardCheck CollectShardHost \
    CollectCarry CollectRowReceipt CollectPostImage CollectRowFinal \
    CollectSeries CollectPair CollectSweep \
    CollectBits CollectWitness CollectRegister CollectFirstSet \
    CollectPayEnd CollectPayPaid CollectPrepare CollectPortfolioEnd \
    CollectLedgerFrame CollectFundsEnd CollectPoolLocator \
    CollectPoolSweep WithdrawBuffers WithdrawHost \
    WithdrawHandoff WithdrawOutput WithdrawEntry Tick TickProof Release \
    TickRound TickDivide TickQuotient TickPage \
    TickIndex TickScratch TickCompute TickLocate \
    TickLocationImage ReleasePayment ReleaseSettle ReleaseRoute \
    ReleaseBalance \
    TickMemberFunds TickMemberWeight TickMemberFrame TickMemberActive \
    TickMemberLive TickMemberClear TickMemberRoute TickMemberImage \
    TickMemberRead TickMemberTag TickAfter \
    TickBefore TickPriorPage \
    TickSelect TickHeader TickAddress \
    TickVisit TickCell TickCellGuard \
    TickBacking TickEnvelope TickInspect \
    TickOldCell TickPriorReceipt \
    TickDelta TickRemainder TickPatch \
    TickAdjust TickMaskWrite TickCounter \
    TickStore TickPost TickBody \
    TickExit TickDebited TickDeparture \
    TickGeneration TickStamp TickEnter \
    TickCredited TickArrival \
    TickRevisit TickReadback TickRewrite \
    TickPath TickHandoff TickTransit \
    TickDispatch TickRecord TickMigrate \
    TickDirectory TickAdmission TickRule \
    TickAgreement TickProjection TickAccounting \
    TickReceipt \
    ReleaseBuffer ReleaseLogHeader ReleaseLogClose \
    ReleaseChanged ReleaseRevision ReleaseMember \
    ReleaseRecordEvent ReleaseLive ReleaseIndexed \
    ReleaseInactive \
    ReleasePayStore ReleaseLedger ReleaseMoney \
    ReleaseFinish ReleaseContinuity ReleaseBranch \
    ReleaseCarry ReleaseEnd ReleaseAttempt \
    ReleaseSlot ReleaseQuote ReleasePool \
    ReleaseCharged ReleaseChargeFrame ReleaseChargeImage \
    ReleaseChargeLedger ReleaseCollectRow ReleaseCollectPaid \
    ReleaseCollectCheck \
    ReleaseReorder ReleaseFlow ReleaseFlowMember \
    ReleaseFlowPages ReleaseFlowInputs ReleaseFlowTail \
    ReleaseFlowBank ReleaseFlowWrite ReleaseFlowResult \
    ReleaseFlowRefusal \
    ReleaseRequest ReleaseHost ReleaseDispatch \
    ReleaseNext ReleaseArrival ReleaseBridge \
    ReleaseReceipt ReleaseReject ProgramProofs; do
    lean -DautoImplicit=false -DwarningAsError=true -R "$here" -o "$out/$mod.olean" "$here/$mod.lean"
  done
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" "$here/CheckOwner.lean"
  lean -DautoImplicit=false -DwarningAsError=true -R "$here" "$here/Statements.lean" >"$out/statements.txt"
  diff -u "$here/statements.txt" "$out/statements.txt"
  leanchecker --fresh ProgramProofs
  "$bin/lean-svm" build Owner Program.Owner.entry --certify -o "$out/owner.so"
  "$bin/lean-svm" build Govern Program.Govern.entry --certify -o "$out/govern.so"
  "$bin/lean-svm" build Create Program.Create.entry --certify -o "$out/create.so"
  "$bin/lean-svm" build Register Program.Register.entry --certify -o "$out/register.so"
  "$bin/lean-svm" build Observe Program.Observe.entry --certify -o "$out/observe.so"
  "$bin/lean-svm" build Activate Program.Activate.entry --certify -o "$out/activate.so"
  "$bin/lean-svm" build Fund Program.Fund.entry --certify -o "$out/fund.so"
  "$bin/lean-svm" build Cash Program.Cash.entry --certify -o "$out/cash.so"
  "$bin/lean-svm" build Release Program.Release.entry --certify -o "$out/release.so"
  (cd "$out" && shasum -a 256 -c "$here/owner.sha256" "$here/govern.sha256" "$here/create.sha256" "$here/register.sha256" "$here/observe.sha256" "$here/activate.sha256" "$here/fund.sha256" "$here/cash.sha256" "$here/release.sha256")
)
python3 -B onchain-lean/audit/engine.py "$rust" "$out/owner.so" | tee "$out/signed.log"
if [[ ${3:-} == --kernel ]]; then
  cd "$compiler"
  export LEAN_PATH="$build_path"
  failed=0
  for mod in Owner Govern Create Register Observe Activate Fund Cash Release; do
    name=$(printf '%s' "$mod" | tr '[:upper:]' '[:lower:]')
    "$bin/cert-diagnostics" "$mod" "Program.$mod.entry" "$out/$name.so" \
      >"$out/$name.diag" 2>&1 || failed=1
    "$bin/lean-svm" certify "$mod" "Program.$mod.entry" --so "$out/$name.so" --kernel-proof \
      --jobs "${LEAN_NUM_THREADS:-1}" >"$out/$name.kernel" 2>&1 || failed=1
    tail -6 "$out/$name.kernel"
  done
  exit "$failed"
fi
