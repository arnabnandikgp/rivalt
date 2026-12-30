import BankDecisionCode

namespace Program.BankEpochCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundFinalPlan FundChunk FundEpochContext FundEpoch
variable {e tmp : Ptr} {bps : UInt16} {n : UInt32}

theorem saved (h : FundDecisionWrite.Input s e k tmp bps n stop now a f y) :
    outcome (FundDecisionWrite.save e k tmp (FundContext.period f) bps n stop now (reason a f y) s) =
      BankDecisionCode.expected f (close a) now.toNat y.2 := by
  have lim := k.toNat_lt
  have high := h.high
  have low := h.below
  have room : e.toNat+208 ≤ 2^64 := by omega
  obtain ⟨u,op,ch⟩ := FundObservation.run h.capWord h.count h.integral h.low room h.high h.mark h.size a
  have d := BankDecisionCode.decision (FundDecisionWrite.input h ch)
  rw [h.closed] at d
  unfold FundDecisionWrite.save
  exact BankGateCode.read op d

variable (h : FundEpochContext.Input s fp xp stop now e a f x c)
include h

theorem step (time : int a 205 8 ≤ c.time) (observed : Integrated a f x y)
    (out : FundIntegral.Result (alloc s) t (FundEpochContext.tmp s) y) :
    outcome (FundEpoch.last (ptr fp f) e (FundEpochContext.tmp s) (FundContext.period f)
      stop now (s.readU16 (fp+51)) t) = BankDecisionCode.expected f (close a) c.time.toNat y.2 := by
  have info := history h out observed time
  obtain ⟨fr,_⟩ := unchanged h out
  have high := h.high
  have low := h.above
  have im := (fr.source (show FundBuffer.Source s fp f.data from ⟨h.fund,by omega⟩)).image
  have p := FundContext.profile f
  have size := info.span
  have cov : (t.readU32 (FundEpochContext.tmp s+16)).toUInt64.toNat = y.2 := by rw [UInt32.toNat_toUInt64,out.covered]
  have year := h.window.upper
  have tm := (FundSampleGuard.unsigned h.time (by omega)).1
  have nowEq : now.toNat = c.time.toNat := by omega
  have check := FundReason.checked im h.fs h.count stop (FundContext.period f)
    (t.readU32 (FundEpochContext.tmp s+16)).toUInt64 h.window.range (by omega) (by omega)
  rw [cov,p.1,FundEpochContext.closing h] at check
  have read : loadU32 (FundEpochContext.tmp s) 16 t = .ok (t.readU32 (FundEpochContext.tmp s+16)) t := rfl
  unfold FundEpoch.last
  apply BankGateCode.read read
  apply BankGateCode.read check
  rw [← nowEq]
  exact saved info

end Program.BankEpochCode
