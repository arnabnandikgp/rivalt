import BankPremiumCode

namespace Program.BankReportWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace
open FundSampleStage BankGuarded
variable {rp i clk : Ptr} {rep risk fund prev : Raw} {ix : Bytes} {price : Quotient}
    (h : FundSampleSpace.Input s rp mp ap fp xp i clk rep m risk fund prev ix c)

theorem guard (start now seq x : Ptr) : Only 6031 (FundSampleGuard.check start now seq x) := by
  unfold FundSampleGuard.check
  apply BankFundOutcome.bind
  · intro _ _ _ bad;contradiction
  intro
  exact gate _ _

include h in
theorem core (st : Stage s t (buf s) c price) (clock : now.toBitVec.toInt = c.time) :
    AtState t (FundSampleCore.core rp mp ap fp xp i (buf s) now) 6031 := by
  have im := h.images st.frame
  have prior := FundIntegral.previous im.acc im.accSize
  have timer := FundSampleGuard.time h st.frame clock
  have pre := FundThrough.run (place h st) prior timer 6031
  unfold FundSampleCore.core
  apply afterRead (FundContext.seconds im.fund im.fundSize)
  apply afterWord
  apply afterWord
  have spec : FundSpec.Spec t (FundSampleGuard.check (FundContext.stop t ap-FundContext.period fund)
      now (t.readU64 (xp+50)) xp)
      (FundSampleGuard.allowed (FundContext.stop t ap-FundContext.period fund) now
        (t.readU64 (xp+50)) (t.readU64 (xp+58))) (fun w => w = t) :=
    ⟨fun yes => ⟨_,(FundSampleGuard.checked ..).mpr ⟨yes,rfl⟩⟩,fun ok => (FundSampleGuard.checked ..).mp ok⟩
  apply afterGuard spec (guard _ _ _ _)
  intro u _ eq
  subst u
  apply afterGuard pre (BankIntegralCode.through _ _ _ _ _ _)
  intro v _ out
  obtain ⟨_,ok,_⟩ := FundSampleCore.output h st clock out (t.readU64 (xp+50)+1)
  exact success ok

end Program.BankReportWrite
