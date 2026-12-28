import BankCurrent

namespace Program.BankCancellation
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

open BankGrantUse BankUse
variable {v : Mandate}

/-! Approved live direct cancellation rule. Both order encodings
must share it. This projection does not model order validity, keeper
authority, expiry of the order itself, or the accounting transition. -/
def direct (m : Raw) (who : Key) (time : Int) :=
  byte m 79 == 0 && permitted m who time 2

theorem closed (off : byte m 82 = 1) : direct m who time = false := by
  simp [direct,permitted,off]

theorem current (h : Applied m out v) :
    direct out who time = true ↔ byte m 79 = 0 ∧ (who = key m 42 ∨ active v who time 2) := by
  rw [direct,Bool.and_eq_true,beq_iff_eq,h.kind,authority h]

theorem delegated (h : Applied m out v) (trader : byte m 79 = 0) (other : who ≠ key m 42) :
    direct out who time = true ↔ who = v.address ∧ time < v.expiry ∧ v.flags &&& 2 ≠ 0 := by
  simp only [current h,trader,other,false_or,true_and,active]

theorem inactive (h : Applied m out v) (other : who ≠ key m 42) (old : BankCurrent.Lapsed v who time) :
    direct out who time = false := by
  apply Bool.eq_false_iff.mpr
  intro yes
  have live := ((current (time := time) (who := who) h).mp yes).2.resolve_left other
  apply BankMandate.disabled _ live
  rcases old with off|expired|different
  · exact Or.inl off
  · exact Or.inr (Or.inl expired)
  · exact Or.inr (Or.inr (Or.inl different))

theorem independent (h : Applied m out v) (trader : byte m 79 = 0) (other : who ≠ key m 42)
    (named : who = v.address) (live : time < v.expiry) :
    (direct out who time = true ↔ v.flags &&& 2 ≠ 0) ∧
    (openOrder out who time = true ↔ v.flags &&& 1 ≠ 0) ∧
    (requestProfit out who time 1 = true ↔ v.flags &&& 4 ≠ 0) := by
  subst who
  simp only [current h,standing h,payout h,trader,other,false_or,active,live,true_and,iff_self]

theorem separate (h : Applied m out v) (trader : byte m 79 = 0) (other : who ≠ key m 42)
    (named : who = v.address) (live : time < v.expiry) (only : v.flags = 2) :
    direct out who time = true ∧ openOrder out who time = false ∧
    requestProfit out who time 1 = false ∧ route out who time seq = false := by
  obtain ⟨d,o,pay⟩ := independent h trader other named live
  rw [only] at d o pay
  refine ⟨d.mpr (by decide),Bool.eq_false_iff.mpr (mt o.mp (by decide)),
    Bool.eq_false_iff.mpr (mt pay.mp (by decide)),Bool.eq_false_iff.mpr ?_⟩
  intro yes
  have use := BankCurrent.trader h other (by rw [trader];decide) yes
  exact use.2.2 (by rw [only];decide)

theorem tradeOnly (h : Applied m out v) (other : who ≠ key m 42) (only : v.flags = 1) :
    direct out who time = false := by
  apply Bool.eq_false_iff.mpr
  intro yes
  have use := ((current (time := time) (who := who) h).mp yes).2.resolve_left other
  exact use.2.2 (by rw [only];decide)

end Program.BankCancellation
