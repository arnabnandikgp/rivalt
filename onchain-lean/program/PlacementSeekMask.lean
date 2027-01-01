import PlacementSeekFound

namespace Program.PlacementSeekMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}
variable {idx bits old pid id : Ptr}
open PlacementBankTail (count)

def AtKey (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (k : Key) (idx : Ptr) :=
  10+idx.toNat < xs.length ∧ (descriptor xs (10+idx.toNat)).isDup = false ∧
  (record s p xs (10+idx.toNat)).account.key = k ∧
  ∀ j, 10 ≤ j → j < 10+idx.toNat → (descriptor xs j).isDup = false →
    (record s p xs j).account.key ≠ k

def Original (xs : List SerializedAccSpec) (bits : Ptr) :=
  ∀ j, bits.toNat.testBit j = true →
    10+j < xs.length ∧ (descriptor xs (10+j)).isDup = false

theorem empty (xs : List SerializedAccSpec) : Original xs 0 := by
  intro j seen
  simp at seen

theorem add (before : Original xs old) (hit : AtKey s p xs k idx) (cap : xs.length ≤ 74) :
    Original xs (old ||| (1 <<< idx)) := by
  intro j seen
  have lt := hit.1
  rcases (CollectLookup.shift _ _ (by omega) j).mp seen with prior|rfl
  · exact before _ prior
  · exact ⟨lt,hit.2.1⟩

theorem complete (wire : ValidSerializedInput s p xs len) (many : 10 ≤ xs.length)
    (cap : xs.length ≤ 74) (orig : Original xs bits)
    (ok : PlacementExtras.complete (count xs) bits = true) :
    ∀ j, 10 ≤ j → j < xs.length → (descriptor xs j).isDup = false := by
  have countEq : (count xs).toNat = xs.length-10 := by
    have eq := MakerRoute.countEq wire
    rw [count,UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,eq];exact many),
      eq,show (10:Ptr).toNat = 10 by rfl]
  change (bits == CollectMask.mask (count xs)) = true at ok
  rw [beq_iff_eq,CollectMask.allBits _ _ (by omega),countEq] at ok
  intro j lo hi
  have good := (orig (j-10) ((ok _).mpr (by omega))).2
  rwa [Nat.add_sub_of_le lo] at good

variable (h : BankObserved.Input s p xs len) (fr : Frame s t used)
    (many : 10 ≤ xs.length) (target : KeyAt t q k)
include h fr many target

theorem selected (nz : left ≠ 0)
    (ok : Collect.seek (accPtr p xs 10) q (count xs) t = .ok left u) :
    u = t ∧ AtKey s p xs k (count xs-left) := by
  have size : (count xs).toNat = xs.length-10 := by
    have eq := MakerRoute.countEq h.wire
    rw [count,UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,eq];exact many),
      eq,show (10:Ptr).toNat = 10 by rfl]
  obtain ⟨eq,pos,le,j,idx,mark,key,first⟩ :=
    PlacementSeekFound.found h fr target size (by omega) nz ok
  have loc : 10+(count xs-left).toNat = j := by
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega))]
    omega
  refine ⟨eq,?_⟩
  rw [AtKey,loc]
  exact ⟨by omega,mark,key,first⟩

end Program.PlacementSeekMask
