import BankRetireComplete

namespace Program.MakerExitRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
/- Clearing's retire_maker is distinct from closing an ordinary margin.
The registration supplies the ID for both address checks. -/
variable {r m : Raw}
def selector : Bytes := [32,160,226,218,211,189,19,87]
def tag : Bytes := [231,196,106,151,199,213,13,66]

def retire (r m : Raw) : Option (Raw × Raw) := do
  guard (Venue.Owner.clear m && word m 83 == 0 && Wire.read m.data 99 2 == 0)
  let seq ← Transfer.next (word m 101)
  let epoch ← Transfer.next (word r 206)
  return ({r with data := put (write64 r.data 206 epoch) 214 [0]},
    {m with data := put (write64 m.data 101 seq) 82 [1]})

def Free (m : Raw) :=
  word m 83 = 0 ∧ Wire.read m.data 99 2 = 0 ∧ word m 91 = 0 ∧
    word m (154+96*Wire.read m.data 150 4) = 0 ∧
    ∀ i, i < Wire.read m.data 150 4 → OwnerFrame.Unencumbered m.data (154+96*i)

theorem decision {rr mm : Raw} :
    retire r m = some (rr,mm) ↔
      Free m ∧ ∃ seq epoch : UInt64,
      seq.toNat = (word m 101).toNat+1 ∧ epoch.toNat = (word r 206).toNat+1 ∧
      rr = {r with data := put (write64 r.data 206 epoch) 214 [0]} ∧
      mm = {m with data := put (write64 m.data 101 seq) 82 [1]} := by
  simp [retire,guard,Option.bind_eq_some_iff,Transfer.next_iff,
    OwnerContract.clear_iff,OwnerFrame.everySlot,Free]
  grind

theorem refusal :
    retire r m = none ↔ ¬Free m ∨ (word m 101).toNat+1 ≥ 2^64 ∨
      (word r 206).toNat+1 ≥ 2^64 := by
  constructor
  · intro no
    apply Classical.byContradiction
    intro bad
    have free : Free m := Classical.byContradiction fun h => bad (.inl h)
    have a : (word m 101).toNat+1 < 2^64 :=
      Nat.lt_of_not_ge fun h => bad (.inr (.inl h))
    have b : (word r 206).toNat+1 < 2^64 :=
      Nat.lt_of_not_ge fun h => bad (.inr (.inr h))
    have witness := (decision (r := r) (m := m) (rr := _) (mm := _)).mpr
      ⟨free,UInt64.ofNat _,UInt64.ofNat _,Nat.mod_eq_of_lt a,Nat.mod_eq_of_lt b,rfl,rfl⟩
    rw [no] at witness
    contradiction
  · intro no
    cases result : retire r m with
    | none => rfl
    | some pair =>
      obtain ⟨rr,mm⟩ := pair
      obtain ⟨free,u,v,seq,epoch,_⟩ := decision.mp result
      have := u.toNat_lt
      have := v.toNat_lt
      rcases no with fail|fail|fail
      · exact (fail free).elim
      · omega
      · omega

end Program.MakerExitRule
