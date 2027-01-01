import CancelWalkSetup
import CancelCrossPathCheck

namespace Program.CancelWalkCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book Ordered)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Located Mapped marks)
open PlacementCrossVisit (ordinal)
open PlacementCrossPosition (valid)
open PlacementPreview (sound)
open PlacementCrossFrame (pos)
open CancelHealth (exposed)
open CancelKeeperBalance (Balance)
open CollectSequence (bind refused)

variable {b : Book} {s t u : SvmState} {keys next : List Key} {xs ys : List Row}
    {cash i n k : Nat} {bad : Bool} {risk : Raw} {a : Ptr}
open CancelWalkFrame (Effect State)

open PlaceIndex (count)
open CancelKeeperGate (live)
open CancelKeeperWalk (cross)
open CancelWalkSetup (Input scan)
open CancelWalkDecision (eligible covers)
open CancelWalkPrefix (Ready)
open CancelCrossPathCheck (Check)
open scoped Classical
variable {domain pid first size clock : Ptr} {done : Bool}

/-- The answer is derived from the input portfolio. A false result is a
successful health check with unused accounts, refused later by settlement. -/
noncomputable def answer (b : Book) : Option Bool :=
  if live b.m ∧ Ready b (count b.m) ∧ eligible b (count b.m) (word b.m 83) (word b.m 91)
  then some (covers b (count b.m)) else none

theorem iffSome : answer b = some done ↔ live b.m ∧
    CancelWalkResult.Granted b (count b.m) (word b.m 83) (word b.m 91) done := by
  unfold answer CancelWalkResult.Granted
  split
  · next h => simp [h.1,h.2.1,h.2.2,eq_comm]
  · next h =>
    exact iff_of_false (by simp) (fun x => h ⟨x.1,x.2.1,x.2.2.1⟩)

theorem check (h : Input s b domain pid first size clock) :
    Check s b.m (cross domain pid first size clock b.p) (answer b) := by
  obtain ⟨base,init,fr,eq⟩ := CancelWalkSetup.setup h (word b.m 91)
  have num : (UInt64.ofNat (count b.m)).toNat = count b.m := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by have := h.cap;omega)]
  have test (done : Bool) :
      ((∃ t, scan b size (word b.m 91) base = .ok done t) ↔
        CancelWalkResult.Granted b (count b.m) (word b.m 83) (word b.m 91) done) ∧
      (∀ t, scan b size (word b.m 91) base = .ok done t →
        Effect b base t (240*count b.m)) := by
    have run := CancelWalkResult.result (count:=UInt64.ofNat (count b.m))
      (amount:=word b.m 83) (total:=word b.m 91) (done:=done) (b:=b) (base:=base)
      (by rwa [num]) h.setup.number
    rw [num] at run
    exact run
  constructor
  · intro done
    simp only [eq,iffSome]
    by_cases yes : live b.m
    · rw [ite_eq_left yes,and_iff_right yes];exact (test done).1
    · simp [yes]
  · intro done t op
    rw [eq] at op
    split at op
    · have effect := (test done).2 t op
      have depth := fr.level
      have bound := effect.cost
      have low := effect.lower
      have top := CancelWalkSetup.top h
      have := h.cap
      have := h.space
      exact ⟨⟨s.stackSp.toNat-t.stackSp.toNat,by omega,
        fun j ge => (effect.keep j (by omega)).trans (fr.keep j ge),effect.trace.trans fr.trace⟩,
        by omega⟩
    · contradiction

theorem covered (ok : answer b = some true) :
    Cross.accountSet b.xs (CancelWalkPrefix.used b (count b.m)) = true ∧
    CancelHealth.breach (word b.m 83).toNat (CancelWalkPrefix.rows b (count b.m)) ∧
    CollectRows.Parsed b (count b.m) (CancelWalkPrefix.rows b (count b.m)) := by
  have passed := (iffSome.mp ok).2
  exact ⟨passed.2.2.symm,passed.2.1.2,(CancelWalkResult.portfolio passed).1⟩

end Program.CancelWalkCheck
