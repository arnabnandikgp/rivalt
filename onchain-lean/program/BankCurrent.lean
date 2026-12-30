import BankGrantUse

namespace Program.BankCurrent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

open BankGrantUse BankUse
variable {v : Mandate}

def Lapsed (v : Mandate) (who : Key) (time : Int) :=
  v.flags = 0 ∨ v.expiry ≤ time ∨ who ≠ v.address

theorem inactive (h : Applied m out v) (other : who ≠ key m 42) (stale : Lapsed v who time)
    (height : Nat) : route out who time seq = false ∧ openOrder out who time = false ∧
      requestProfit out who time height = false := by
  have no (b : UInt8) : ¬ active v who time b := by
    apply disabled
    rcases stale with off|late|changed
    · exact Or.inl off
    · exact Or.inr (Or.inl late)
    · exact Or.inr (Or.inr (Or.inl changed))
  refine ⟨Bool.eq_false_iff.mpr ?_,Bool.eq_false_iff.mpr ?_,Bool.eq_false_iff.mpr ?_⟩
  · intro yes
    exact ((signed (who := who) (seq := seq) (time := time) h).mp yes).2.elim other (no _)
  · intro yes
    exact ((standing (who := who) (time := time) h).mp yes).2.elim other (no _)
  · intro yes
    exact ((payout (who := who) (time := time) h height).mp yes).2.elim other (no _)

theorem separate (h : Applied m out v) (other : who ≠ key m 42) (height : Nat) :
    (requestProfit out who time height = true ↔ height = 1 ∧ active v who time 4) ∧
    (openOrder out who time = true ↔ byte m 79 = 0 ∧ active v who time 1) ∧
    (route out who time seq = true ↔
      seq.toNat = (word m 101).toNat+1 ∧ active v who time (if byte m 79 == 1 then 8 else 1)) := by
  simp only [signed h,standing h,payout h,other,false_or,iff_self,true_and]

theorem noPayment (h : Applied m out v) (other : who ≠ key m 42) (height : Nat)
    (missing : v.flags &&& 4 = 0) : requestProfit out who time height = false := by
  apply Bool.eq_false_iff.mpr
  intro yes
  exact ((separate (time := time) (seq := 0) h other height).1.mp yes).2.2.2 missing

theorem noNested (h : Applied m out v) {height : Nat} (nested : height ≠ 1) :
    requestProfit out who time height = false :=
  Bool.eq_false_iff.mpr fun yes => nested ((payout (who := who) (time := time) h height).mp yes).1

theorem trader (h : Applied m out v) (other : who ≠ key m 42)
    (ordinary : byte m 79 ≠ 1) (use : route out who time seq = true) : active v who time 1 := by
  have activeGrant := ((separate (time := time) (seq := seq) h other 1).2.2.mp use).2
  simpa only [ordinary,beq_iff_eq,ite_false] using activeGrant

theorem maker (h : Applied m out v) (other : who ≠ key m 42)
    (lane : byte m 79 = 1) (use : route out who time seq = true) : active v who time 8 := by
  have activeGrant := ((separate (time := time) (seq := seq) h other 1).2.2.mp use).2
  simpa only [lane,beq_self_eq_true,ite_true] using activeGrant

end Program.BankCurrent
