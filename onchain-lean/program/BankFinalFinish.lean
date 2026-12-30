import BankFinalStage

namespace Program.BankFinalFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankTrace BankAdminAttempt
variable {s t u v : SvmState} {p q d mp ap fp xp pid : Ptr}
open WideMemory Epoch FundingWire FundSettlement FundFinalPlan FundChunk FundEvent FundEventBody FundLedger
open FundClose FundCloseInput
variable {old stop now clock : Ptr} {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundAttempt

theorem timed (h : Input s mp ap fp xp m a f x c) (ready : FundContext.Ready a f x)
    (eq : old.toNat = epoch a) : Quiet s (FundFinish.timed mp ap fp xp old) := by
  have op : FundFinish.timed mp ap fp xp old s = FundCloseStage.stage mp ap fp xp old (clk s) (stamp s) :=
    FundSampleRoute.readThen (FundCloseStage.stage mp ap fp xp old) (FundCloseInput.read h).1
  intro code t failed
  rw [op] at failed
  have trace : traceOf (stamp s) = traceOf s := (FundCloseInput.read h).2.quiet
  exact (BankFinalStage.run h ready eq code t failed).trans trace

theorem quiet (h : Input s mp ap fp xp m a f x c) (old : Ptr) :
    Quiet s (Fund.finish mp ap fp xp old) := by
  rw [FundFinish.parts]
  apply thenQuiet (BankFundTrace.context _ _ _)
  rintro ⟨⟩ t pass
  obtain ⟨ready,same⟩ := (FundContext.checked h.data t).mp pass
  subst t
  unfold FundFinish.checkEpoch
  apply BankFinalStage.wordThen (p := ap) (i := 197)
  apply gate
  intro yes
  rw [beq_iff_eq,← UInt64.toNat_inj] at yes
  exact timed h ready (yes.symm.trans (read64 h.data.risk 197 (by rw [h.data.riskSize];decide)))

end Program.BankFinalFinish
