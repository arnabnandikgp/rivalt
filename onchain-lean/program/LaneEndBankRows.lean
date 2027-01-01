import LaneEndSelect

namespace Program.LaneEndBankRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
open LaneEndFrame LaneEndAdvance LaneEndTailKeys
variable {p len n pid : Ptr} {xs : List SerializedAccSpec} {i j used : Nat}
    {e : FirmRule.Env} {find : List Bytes → Option Key}

abbrev ptr (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) := dataPtr (accPtr p xs i)

structure Prefix (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) : Prop where
  input : BankObserved.Input s p xs len
  fresh : BankOriginal.Unique xs
  many : 6 ≤ xs.length
  bs : (record s p xs 1).data.length = 76
  ms : (record s p xs 3).data.length = 1698
  ls : (record s p xs 4).data.length = 191
  ps : (record s p xs 5).data.length = 157
  linked : key (record s p xs 4) 46 = (record s p xs 5).account.key

variable (h : Prefix s p len xs)
include h

theorem table : BankTable.Table s p xs len := ⟨h.input.wire,h.input.low,h.fresh⟩

theorem before (le : i < j) (hi : j < xs.length) :
    (ptr p xs i).toNat + (record s p xs i).data.length ≤ (keyPtr (accPtr p xs j)).toNat := by
  have bound := BankRegion.ends (table h) (Nat.lt_trans le hi) le (Nat.le_of_lt hi)
  change (ptr p xs i).toNat+_ ≤ _ at bound
  rw [BankTable.size,(BankTable.bound (table h) hi).key]
  omega

theorem apart (le : i < j) (hi : j < xs.length) :
    (ptr p xs i).toNat + (record s p xs i).data.length ≤ (ptr p xs j).toNat := by
  have bound := before h le hi
  have key := (BankSpan.before (BankTable.bound (table h) hi)).1
  unfold ptr at *
  omega

theorem position (lo : 5 < j) (hi : j < xs.length) :
    (ptr p xs 5).toNat+157 ≤ (ptr p xs j).toNat := by
  rw [← h.ps]
  exact apart h lo hi

theorem separated (hi : i < xs.length) (hj : j < xs.length)
    (sz : (record s p xs i).data.length = 100) (ls : (record s p xs j).data.length = 76) :
    (ptr p xs i).toNat+100 ≤ (ptr p xs j).toNat ∨
    (ptr p xs j).toNat+76 ≤ (ptr p xs i).toNat := by
  have ne : i ≠ j := by intro eq;subst j;omega
  rcases Nat.lt_or_gt_of_ne ne with lt|gt
  · exact .inl (by rw [← sz];exact apart h lt hj)
  · exact .inr (by rw [← ls];exact apart h gt hi)

def loc (h : Prefix s p len xs) : Loc :=
  ⟨ptr p xs 3,ptr p xs 4,ptr p xs 5,
   by rw [← h.ms];exact apart h (by decide) (Nat.lt_of_lt_of_le (by decide) h.many),
   by rw [← h.ls];exact apart h (by decide) (Nat.lt_of_lt_of_le (by decide) h.many)⟩

theorem image (fr : Frame s t used) (hi : i < xs.length) :
    BytesAt t (ptr p xs i) (record s p xs i).data := by
  have slot := BankTable.slot (table h) hi
  exact OwnerScratch.keepInput slot.data (Nat.le_trans h.input.low slot.high) (below fr)

theorem inputs (fr : Frame s t used) :
    LaneEndAdvance.Input t (ptr p xs 1) (loc h) (record s p xs 1) (record s p xs 3)
      (record s p xs 4) (record s p xs 5) := by
  have many := h.many
  refine ⟨?_,⟨image h fr (by omega),h.bs⟩,⟨image h fr (by omega),h.ms⟩,
    ⟨image h fr (by omega),h.ls⟩,⟨image h fr (by omega),h.ps⟩⟩
  rw [← h.bs]
  exact apart h (j:=3) (by decide) (by omega)

theorem setup (fr : Frame s t used) (room : 464 < t.stackSp.toNat) (align : t.stackSp.toNat%8 = 0) :
    Setup t (ptr p xs 1) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5)
      (loc h) (record s p xs 3) (record s p xs 4) (record s p xs 5) := by
  have many := h.many
  have small := fr.level
  have bound := h.input.low
  have under : t.stackSp.toNat ≤ ACC_MEM_LO.toNat := by omega
  have high := Nat.le_trans under (BankTable.slot (table h) (i:=1) (by omega)).high
  refine ⟨room,under,align,high,rfl,rfl,rfl,h.linked,?_,?_,?_,?_,?_,?_,?_,?_,?_⟩
  · exact (keyAfter (BankTable.slot (table h) (by omega)).info.address fr).bytes
  · exact (keyAfter (BankTable.slot (table h) (by omega)).info.address fr).bytes
  · exact (keyAfter (BankTable.slot (table h) (by omega)).info.address fr).bytes
  · rw [← h.bs];exact before h (by decide) (by omega)
  · exact (BankSpan.before (BankTable.bound (table h) (i:=3) (by omega))).1
  · rw [← h.ms];exact before h (i:=3) (by decide) (by omega)
  · exact (BankSpan.before (BankTable.bound (table h) (i:=4) (by omega))).1
  · rw [← h.ls];exact before h (i:=4) (by decide) (by omega)
  · exact (BankSpan.before (BankTable.bound (table h) (i:=5) (by omega))).1

end Program.LaneEndBankRows
