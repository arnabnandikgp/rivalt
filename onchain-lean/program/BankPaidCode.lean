import BankIntegralCode

namespace Program.BankPaidCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundSettlement FundDecision
variable {e : Ptr} (h : FundDecision.Input s k e cap stop now f y)
include h

theorem paid (yes : why (config f) y.2 (validMark f stop.toNat) = 0) :
    outcome (Fund.increment k e (FundContext.period f) cap s) =
      if price f ≤ limit then none else some 6032 := by
  obtain ⟨cover,mark⟩ := (covered ..).mp yes
  have pos : 0 < price f := by
    simp only [validMark,Bool.and_eq_true,decide_eq_true_eq] at mark
    unfold price
    omega
  have profile := (FundContext.profile f).2
  let z : FundClip.Terms := ⟨config f,y.2,price f,y.1⟩
  have args : FundIncrement.Input s k e (FundContext.period f) cap z :=
    ⟨h.room,h.below,h.size,(FundContext.profile f).1,h.capWord,h.coverage,
      congrArg Int.toNat h.mark,h.mag,by change (config f).seconds ≤ _;omega,
      by change 0 < y.2;omega,h.span,h.integral⟩
  have cond : price f ≤ limit ↔ FundIncrement.Allowed z :=
    ⟨fun le => ⟨pos,le,h.valid⟩,fun ok => ok.2.1⟩
  by_cases ok : price f ≤ limit
  · obtain ⟨_,pass⟩ := (FundDecision.paid h yes).complete ok
    rw [pass,ite_eq_left ok];rfl
  have no := mt ((FundIncrement.guard args).mp) (mt cond.mpr ok)
  rw [ite_eq_right ok,FundIncrement.parts,FundIncrement.staged]
  have reject (b : Bool) (state : SvmState) (next : Unit → SolanaM Unit)
      (fail : ¬ b = true) :
      outcome ((SolanaM.require b 6032 >>= next) state) = some 6032 := by
    cases b <;> first | rfl | contradiction
  exact reject _ (FundIncrement.alloc s) (fun _ =>
    FundIncrementCore.compute (FundIncrement.scratch s) (e+160) (e+128)
      (s.readU32 (e+124)).toUInt64 cap (FundContext.period f) (s.readU64 (k+0))) no

end Program.BankPaidCode
