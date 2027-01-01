import CancelIsolatedIndex

namespace Program.CancelAliasMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}
variable {idx bits old pid id : Ptr}
open CancelIsolatedIndex (count)

open CancelIsolatedIndex (First)

def Original (xs : List SerializedAccSpec) (bits : Ptr) :=
  ∀ j, bits.toNat.testBit j = true →
    7+j < xs.length ∧ (descriptor xs (7+j)).isDup = false

theorem empty (xs : List SerializedAccSpec) : Original xs 0 := by
  intro j seen
  simp at seen

theorem add (before : Original xs old) (hit : First s p xs k idx) (cap : xs.length ≤ 71) :
    Original xs (old ||| (1 <<< idx)) := by
  intro j seen
  have lt := hit.1
  rcases (CollectLookup.shift _ _ (by omega) j).mp seen with prior|rfl
  · exact before _ prior
  · exact ⟨lt,hit.2.1⟩

theorem complete (wire : ValidSerializedInput s p xs len) (many : 7 ≤ xs.length)
    (cap : xs.length ≤ 71) (orig : Original xs bits)
    (ok : PlacementExtras.complete (count xs) bits = true) :
    ∀ j, 7 ≤ j → j < xs.length → (descriptor xs j).isDup = false := by
  have countEq : (count xs).toNat = xs.length-7 := by
    have eq := MakerRoute.countEq wire
    rw [count,UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,eq];exact many),
      eq,show (7:Ptr).toNat = 7 by rfl]
  change (bits == CollectMask.mask (count xs)) = true at ok
  rw [beq_iff_eq,CollectMask.allBits _ _ (by omega),countEq] at ok
  intro j lo hi
  have good := (orig (j-7) ((ok _).mpr (by omega))).2
  rwa [Nat.add_sub_of_le lo] at good

variable (h : BankObserved.Input s p xs len) (fr : Frame s t used)
    (many : 7 ≤ xs.length) (target : KeyAt t q k)
include h fr many target

theorem selected (nz : left ≠ 0)
    (ok : Collect.seek (accPtr p xs 7) q (count xs) t = .ok left u) :
    u = t ∧ First s p xs k (count xs-left) := by
  have size : (count xs).toNat = xs.length-7 := by
    have eq := MakerRoute.countEq h.wire
    rw [count,UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,eq];exact many),
      eq,show (7:Ptr).toNat = 7 by rfl]
  obtain ⟨eq,pos,le,j,idx,mark,key,first⟩ :=
    PlacementSeekFound.found h fr target size (by omega) nz ok
  have loc : 7+(count xs-left).toNat = j := by
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega))]
    omega
  refine ⟨eq,?_⟩
  rw [First,loc]
  exact ⟨by omega,mark,key,first⟩

end Program.CancelAliasMask
