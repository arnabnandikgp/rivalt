import BankGuarded

namespace Program.BankDepthLimits
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open WideMemory Epoch FundDepth FundScratch BankGuarded
variable {ix target price lots bps : Ptr} {bookData : Depth}
open FundLimits

theorem deviation (tmp mid amount cap : Ptr) : Only 6029 (Fund.deviation tmp mid amount cap) := by
  unfold Fund.deviation
  apply BankFundOutcome.bind
  · intro _ _ _ bad;contradiction
  intro
  apply BankFundOutcome.bind
  · unfold Wide.abs
    apply BankFundOutcome.bind
    · intro _ _ _ bad;contradiction
    intro
    split <;> intro _ _ _ bad <;> contradiction
  intro
  iterate 2
    apply BankFundOutcome.bind
    · intro _ _ _ bad;contradiction
    intro
  exact gate _ _

theorem run (h : Layout p q) (r : Prices s p q bookData) (k : bps.toNat = bookData.deviation)
    (f : Fields bookData) (m : Minimal bookData) (o : Ordered bookData) :
    AtState s (limits p q bps) 6029 := by
  have hm := (midBound f).2
  have hc := capBound f
  obtain ⟨hb,ha⟩ := quoteBounds f o
  obtain ⟨u,mul,c⟩ := WideOperation.times s (h.fit 3) (q+32) bps
  rw [r.m,k,Nat.mul_comm,← cap,Nat.mod_eq_of_lt (by omega : cap bookData < 2^128)] at c
  have a := r.after h 3 c
  have step := FundDeviation.deviation u (q+32) (p+16) (h.fit 4) (h.fit 3) (h.sep 4 3)
    (by rw [a.b];exact hb) (by rw [a.m];exact hm)
  have count : value u (cell p q 3) = cap bookData := c.eq
  rw [a.b,a.m,count] at step
  unfold limits
  apply afterRead mul
  apply afterGuard step (deviation _ _ _ _)
  intro v first d
  have b := a.after h 4 d
  have next := FundDeviation.deviation v (q+32) (p+32) (h.fit 4) (h.fit 3) (h.sep 4 3)
    (by rw [b.a];exact ha) (by rw [b.m];exact hm)
  have eq : value v (cell p q 3) = cap bookData := (d.other (h.fit 3) (h.sep 4 3)).trans count
  rw [b.a,b.m,eq] at next
  apply afterGuard next (deviation _ _ _ _)
  intro w second e
  have z := b.after h 4 e
  obtain ⟨post,op,_⟩ := FundRate.run h ⟨f,m,o,first,second⟩ z.m z.b z.a
  exact success op

end Program.BankDepthLimits
