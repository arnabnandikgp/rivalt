import CancelWitnessTail
import CancelGateResult

namespace Program.CancelWitnessAccess
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame after)
open CollectSequence (bind refused)
open CancelWitness (access witnesses)
open CancelWitnessTail (Clean)
open BankReleaseTail (Fresh flag)
open CancelGateInput (slots rows)
open AccountView (dataPtr)
open scoped Classical
variable {s t u : SvmState} {p len height margin extra : Ptr} {packed : Bool}
    {xs : List SerializedAccSpec} {used : Nat} {e : Governance.Env}

def run (p height margin : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  access height (UInt64.ofNat xs.length) margin (accPtr p xs 6) packed

/-- A selector independent of the access executable. The only account
data relevant after the prefix and the remaining markers is mode. -/
noncomputable def result (xs : List SerializedAccSpec) (depth : Nat) (packed : Bool)
    (mode : UInt8) (t : SvmState) : SvmStep Ptr :=
  if depth ≠ 1 then .err 6025 t
  else if Clean xs then
    if xs.length ≤ 71 then
      if Fresh xs then
        if packed = true → mode = 0 then .ok (flag xs) t else .err 6006 t
      else .err 6008 t
    else .err 6011 t
  else .err 2040 t

theorem finish (mode : UInt8) (packed : Bool) :
    (!packed || mode == 0) = true ↔ (packed = true → mode = 0) := by
  cases packed <;> simp

theorem outcome (h : BankObserved.Input s p xs len) (fr : Frame s t used)
    (lo : 7 ≤ xs.length) (height margin : Ptr) (packed : Bool) :
    run p height margin xs packed t =
      result xs height.toNat packed (t.readU8 (margin+78)) t := by
  rw [run,access,result]
  by_cases depth : height.toNat = 1
  · have yes : SolanaM.require (height == 1) 6025 t = .ok () t := by
      rw [show height = 1 from UInt64.toNat_inj.mp depth];rfl
    rw [ite_eq_right (fun h => h depth : ¬height.toNat ≠ 1),bind yes]
    have scan := CancelWitnessTail.run h fr lo
    rw [CancelWitnessTail.result] at scan
    by_cases clean : Clean xs
    · rw [ite_eq_left clean] at scan ⊢
      by_cases cap : xs.length ≤ 71
      · rw [ite_eq_left cap] at scan ⊢
        by_cases fresh : Fresh xs
        · rw [ite_eq_left fresh] at scan ⊢
          have mode : loadU8 margin 78 t = .ok (t.readU8 (margin+78)) t := rfl
          rw [bind scan,bind mode]
          split
          · next yes => rw [(finish _ _).mpr yes];rfl
          · next no =>
            rw [Bool.eq_false_iff.mpr (fun a => no ((finish _ _).mp a))]
            rfl
        · rw [ite_eq_right fresh] at scan ⊢
          rw [refused scan]
      · rw [ite_eq_right cap] at scan ⊢
        rw [refused scan]
    · rw [ite_eq_right clean] at scan ⊢
      rw [refused scan]
  · have no : height ≠ 1 := fun eq => depth (congrArg UInt64.toNat eq)
    rw [ite_eq_left depth,beq_eq_false_iff_ne.mpr no]
    rfl

theorem spec :
    result xs height.toNat packed (t.readU8 (margin+78)) t = .ok extra u ↔
      height.toNat = 1 ∧ xs.length ≤ 71 ∧ (packed = true → t.readU8 (margin+78) = 0) ∧
        Clean xs ∧ Fresh xs ∧ flag xs = extra ∧ t = u := by
  simp only [result,ite_not]
  repeat' split
  all_goals simp_all <;> omega

end Program.CancelWitnessAccess
