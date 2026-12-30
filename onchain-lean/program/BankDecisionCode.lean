import BankGateCode

namespace Program.BankDecisionCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankGateCode Epoch FundSettlement FundDecision

def late (f : Raw) (stop now : Nat) : Option Ptr :=
  if stop+(config f).grace < 2^63 then
    if stop+(config f).grace ≤ now then none else some 6032
  else some 6010

def expected (f : Raw) (stop now n : Nat) : Option Ptr :=
  if why (config f) n (validMark f stop) = 0 then
    if price f ≤ limit then none else some 6032
  else late f stop now

theorem delayed (f : Raw) (room : q.toNat+48 ≤ 2^64) (bound : stop.toNat < 2^63) :
    outcome (FundGrace.wait q stop now (FundContext.period f) s) = late f stop.toNat now.toNat := by
  have size := (FundGrace.grace f).2
  have sum : (stop+FundGrace.delay (FundContext.period f)).toNat =
      stop.toNat+(config f).grace := by
    rw [UInt64.toNat_add,(FundGrace.grace f).1,Nat.mod_eq_of_lt (by omega)]
  unfold late FundGrace.wait
  apply gateThen
  · simp only [decide_eq_true_eq,UInt64.lt_iff_toNat_lt,sum];rfl
  intro _
  apply gateThen
  · simp only [decide_eq_true_eq,UInt64.le_iff_toNat_le,sum]
  intro _
  obtain ⟨_,ok⟩ := (FundGrace.zero s q room).complete trivial
  exact success ok

theorem decision {e : Ptr} (h : FundDecision.Input s k e cap stop now f y) :
    outcome (branch k e (FundContext.period f) cap stop now
      (why (config f) y.2 (validMark f stop.toNat)) s) =
      expected f stop.toNat now.toNat y.2 := by
  simp only [branch,expected,beq_iff_eq]
  split
  · exact BankPaidCode.paid h ‹_›
  · have size := h.size
    have pos : (e+160).toNat = e.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
    exact delayed f (by omega) h.close

end Program.BankDecisionCode
