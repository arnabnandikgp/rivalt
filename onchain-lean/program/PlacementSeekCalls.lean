import PlacementSeekMask

namespace Program.PlacementSeekCalls
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open BankTable (descriptor record)
open AccountImage (KeyAt)
variable {s t u : SvmState} {p len q n left : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {i j used num : Nat}
variable {idx bits old pid id : Ptr}
open PlacementBankTail (count)
open PlacementSeekMask

variable (h : BankObserved.Input s p xs len) (fr : Frame s t used)
    (many : 10 ≤ xs.length) (target : KeyAt t q k)
include h fr many target

theorem index (ok : PlacementExtras.index (accPtr p xs 10) (count xs) q pid t = .ok idx u) :
    AtKey s p xs k idx := by
  simp only [PlacementExtras.index,bind_ok_iff,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,bne_iff_ne] at ok
  obtain ⟨r,v,seek,_,_,⟨⟨nz,_⟩,_⟩,_,_,_,_,_,_,eq,_⟩ := ok
  have hit := (selected h fr many target nz seek).2
  subst idx
  exact hit

theorem legacy (before : Original xs old) (cap : xs.length ≤ 74)
    (ok : PackedWitness.seek (accPtr p xs 10) (count xs) q pid old t = .ok bits u) :
    Original xs bits := by
  simp only [PackedWitness.seek,bind_ok_iff,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,bne_iff_ne] at ok
  obtain ⟨r,v,seek,_,_,⟨⟨nz,_⟩,_⟩,_,_,_,_,_,_,_,_,_,eq,_⟩ := ok
  have hit := (selected h fr many target nz seek).2
  subst bits
  exact add before hit cap

theorem creation (m : Ptr) (cap : xs.length ≤ 74)
    (ok : PackedWitness.creation m id (accPtr p xs 10) (count xs) q pid 0 t = .ok bits u) :
    Original xs bits := by
  simp only [PackedWitness.creation,bind_ok_iff,loadU64_ok_iff,require_ok_iff] at ok
  obtain ⟨_,_,⟨_,rfl⟩,_,_,⟨_,rfl⟩,run⟩ := ok
  exact legacy h fr many target (empty xs) cap run

theorem position (before : Original xs old) (cap : xs.length ≤ 74)
    (ok : PlacementExtras.index (accPtr p xs 10) (count xs) q pid t = .ok idx u) :
    Original xs (old ||| (1 <<< idx)) :=
  add before (index h fr many target ok) cap

end Program.PlacementSeekCalls
