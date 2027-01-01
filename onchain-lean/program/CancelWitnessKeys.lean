import CancelWitnessGate
import CancelIsolatedIndex

namespace Program.CancelWitnessKeys
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame)
open BankWithdrawalCursor (marker)
open CancelWitnessScan (Writes)
open CancelWitnessTail (Clean)
open BankCashAliases (First)
open BankReleaseWire (Fits)
open BankReleaseKeys (Prefix Distinct)
open BankReleaseTail (Fresh Full flag)
open BankTable (descriptor)
open CancelGateInput (slots rows)
open AccountView (dataPtr)
open scoped Classical
variable {s t : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {used : Nat} {e : Governance.Env}

/-- The zero flag certifies an all-original tail directly on the
serialized input, independently of the canonical key assignment. -/
theorem zero (h : BankObserved.Input s p xs len) (lo : 7 ≤ xs.length) :
    flag xs = 0 ↔ CancelIsolatedIndex.Original xs := by
  rw [BankReleaseTail.normal]
  constructor
  · intro full i ge hi
    apply BankShape.original (BankDescriptor.valid h hi)
    exact (BankWithdrawalCursor.read h (BankObserved.initial s) hi).trans
      (full i (by omega) (by omega))
  · intro orig i ge hi
    simp [marker,orig i (by omega) (by omega)]

def Away (keys : Nat → Key) (n : Nat) :=
  ∀ i, 7 ≤ i → i < n → ∀ j, Writes j → keys i ≠ keys j

variable (first : First xs keys) (canon : BankAlias.Canonical xs keys)
    (fit : Fits xs) (pre : Prefix xs)
include first canon fit pre

theorem writers : Clean xs ↔ Away keys xs.length := by
  obtain ⟨lo,hi⟩ := fit
  constructor
  · intro free i ge idx j wr eq
    have low : j < 7 := by unfold CancelWitnessScan.Writes at wr;omega
    have prior (k : Nat) (lt : k < j) (same : keys k = keys i) : False := by
      have dup := (canon.repeated j (by omega)).mpr ⟨k,lt,same.trans eq⟩
      rw [pre j low] at dup
      contradiction
    apply free i (by omega) (by omega)
    rw [first i idx j (by omega) eq.symm prior,UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    exact wr
  · intro clean i ge idx bad
    have rep : marker xs i ≠ 255 := by
      intro eq
      rw [eq] at bad
      exact (show ¬ Writes (255 : UInt8).toNat by unfold CancelWitnessScan.Writes;decide) bad
    obtain ⟨_,eq⟩ := BankWitnessKeys.referenced first canon (i:=i) (by omega) hi rep
    exact clean _ (by omega) (by omega) _ bad eq.symm

theorem extra : flag xs = if BankAlias.Distinct keys xs.length then 0 else 1 := by
  have eq := BankReleaseKeys.original first canon fit pre
  unfold Full at eq
  simp [flag,BankWitnessFlag.extra,eq]

/-- The 6008 test is on the remaining keys alone. A lone repeat of
one of slots 0–3 does not trigger it, and is reported by the flag. -/
theorem decision (h : BankObserved.Input s p xs len) (fr : Frame s t used) :
    CancelWitness.witnesses (accPtr p xs 6) (UInt64.ofNat xs.length) t =
      if Away keys xs.length then
        if xs.length ≤ 71 then
          if Distinct keys xs.length then
            .ok (if BankAlias.Distinct keys xs.length then 0 else 1) t
          else .err 6008 t
        else .err 6011 t
      else .err 2040 t := by
  rw [CancelWitnessTail.run h fr fit.1,CancelWitnessTail.result]
  simp only [writers first canon fit pre,BankReleaseKeys.keysMatch first canon fit,
    extra first canon fit pre]

end Program.CancelWitnessKeys
