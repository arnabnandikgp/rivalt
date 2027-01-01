import PlacementIndividualAliasVisit
import PlacementCrossWalk

namespace Program.PlacementIndividualAliasBlock
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasWindow (Window)
open CollectView (Effect)
open CollectRows (Book)
open PlacementCrossFrame (Frame)
open CollectSerialized (slot)
open Portfolio (Row)
open PlacementPreview (sound)
open PlacementAppend (Balance)
variable {b : Book} {ys : List Row} {risk : Raw} {target : Ptr}

open PlacementIndividualAliasBase (Base Rows high)
open PlacementCrossPosition (valid position cost price)

open PlacementCrossFlag (restrict idle clear)
open PlacementCrossSibling (handle record)

open PlacementCrossVisit (ordinal step branch select)
open PlacementCrossPrefix (spent)

open PlacementCrossWalk (block walk)
variable {k : Nat}

/-- Enter each reached ordinal with sufficient stack, sound prior rows
and an accumulator for those rows. Their exact order is immaterial to
the proof that the final mask excludes aliases. -/
structure Through (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (b : Book) (m : Nat) (target : Ptr) (i : Nat) : Prop where
  current : Base s t p xs len b (m+spent b target i)
  rows : ∃ ys, Rows t b i ys

theorem advance (h : Through s t p xs len b m target i) (cap : i < 16)
    (room : m+240*(i+1) ≤ s.stackSp.toNat)
    (ok : PlacementMarkets.visit b.ctx b.p target (ordinal i) t = .ok () u) :
    Through s u p xs len b m target (i+1) := by
  have level := h.current.win.view.frame.level
  have bound := PlacementCrossPrefix.bound b target i
  obtain ⟨ys,old⟩ := h.rows
  obtain ⟨zs,afterVisit,rows⟩ :=
    PlacementIndividualAliasVisit.visit h.current old cap (by omega) ok
  rw [Nat.add_assoc] at afterVisit
  exact ⟨afterVisit,zs,rows⟩

theorem segment (room : m+240*n.toNat ≤ s.stackSp.toNat)
    (limit : i+k ≤ 16) (h : Through s t p xs len b m target (min n.toNat i))
    (ok : block b target n i k t = .ok () u) :
    Through s u p xs len b m target (min n.toNat (i+k)) := by
  induction k generalizing i t with
  | zero => cases ok;exact h
  | succ k ih =>
    rw [block] at ok
    have eq : (ordinal i).toNat = i := by rw [ordinal,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    split at ok
    · rename_i stop
      rw [UInt64.le_iff_toNat_le,eq] at stop
      cases ok
      rwa [show min n.toNat (i+(k+1)) = min n.toNat i by omega]
    · rename_i more
      rw [UInt64.le_iff_toNat_le,eq] at more
      rw [show min n.toNat i = i by omega] at h
      rw [bind_ok_iff,OwnerContext.one] at ok
      obtain ⟨v,first,rest⟩ := ok
      have entered := advance h (by omega) (by omega) first
      rw [show i+(k+1) = i+1+k by omega]
      exact ih (i:=i+1) (by omega)
        (by rw [show min n.toNat (i+1) = i+1 by omega];exact entered) rest

theorem group (room : m+240*n.toNat ≤ s.stackSp.toNat) (cap : i+4 ≤ 16)
    (h : Through s t p xs len b m target (min n.toNat i))
    (ok : PlacementMarkets.group b.ctx b.p target n (ordinal i) t = .ok () u) :
    Through s u p xs len b m target (min n.toNat (i+4)) := by
  rw [PlacementCrossWalk.four] at ok
  exact segment room cap h ok

end Program.PlacementIndividualAliasBlock
