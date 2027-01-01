import LaneCashProjected

namespace Program.LaneCashPlacementBounds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr keyPtr)
open BankTable (record)
open LaneCashSerial (fixedRows)
open LaneCashSerialInput (data)
open LaneCashGeometry (Sizes)
open BankWithdrawalLayout (zone)
open BankWithdrawalIndex (assigned ptr extent)
open BankWithdrawalTable (tailRows)
open LaneCashLiveInput (Tail)
open LaneCashPageFrame (Apart)
open LaneCashAllocate (base)
variable {s : SvmState} {p len j l b : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
    {i : Nat} {e : FirmRule.Env} {k : Key}

variable (tab : BankTable.Table s p xs len)
include tab

theorem pages (keys : Nat → Key) : Apart (zone tab keys) := by
  intro k j size live ne
  change extent xs keys k = 4393 at size
  obtain ⟨i,eq,_,hi,a⟩ := assigned (show 0 < extent xs keys k by omega)
  obtain ⟨l,hit,_,hl,b⟩ := assigned live
  simp only [extent,eq] at size
  simp only [zone,ptr,eq,hit,extent]
  rcases Nat.lt_trichotomy i l with lt|lt|lt
  · have f := BankRegion.ends tab hi lt (Nat.le_of_lt hl)
    change (dataPtr (accPtr p xs i)).toNat+_ ≤ _ at f
    have e := (BankTable.bound tab hl).data
    omega
  · subst l
    exact (ne (a.symm.trans b)).elim
  · have f := BankRegion.ends tab hl lt (Nat.le_of_lt hi)
    change (dataPtr (accPtr p xs l)).toNat+_ ≤ _ at f
    have e := (BankTable.bound tab hi).data
    omega


theorem ends (hi : i < xs.length) :
    (data p xs i).toNat+(record s p xs i).data.length ≤ (OwnerPair.program p xs len).toNat := by
  have high := tab.wire.noWrap
  have base := tab.wire.aboveAccLo
  have baseEq : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    tab.wire.accPtr_toNat (Nat.le_refl _)
  have first : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have last : (OwnerPair.program p xs len).toNat = (OwnerPair.message p xs).toNat+len.toNat :=
    u64_add_toNat_noWrap (by omega)
  have stop := (BankSlot.setup tab.wire tab.below (BankTable.member hi) (tab.original _ hi)).2
  rw [BankTable.size]
  exact Nat.le_trans stop (by omega)

theorem tail (canon : BankAlias.Canonical xs keys) (lo : 9 ≤ xs.length)
    (sz : Sizes (fixedRows s p xs)) :
    Tail (zone tab keys) (tailRows s p xs) (data p xs 5) (OwnerPair.program p xs len) := by
  constructor
  · have width : (record s p xs 5).data.length = 157 := sz.shape.position
    rw [← width]
    exact ends tab (by omega)
  · intro raw mem
    obtain ⟨i,idx,rfl⟩ := List.mem_map.mp mem
    obtain ⟨j,lt,rfl⟩ := List.mem_range'.mp idx
    simp only [Nat.one_mul]
    rw [(BankWithdrawalLayout.identity tab canon (by omega) (by omega)).1]
    exact ends tab (by omega)

theorem above (hi : i < xs.length) : 0x400000000 ≤ (data p xs i).toNat := by
  have mem := BankTable.bound tab hi
  exact Nat.le_trans mem.base (by unfold data;rw [mem.data];omega)

theorem beforeMargin (lo : 9 ≤ xs.length) :
    (keyPtr (accPtr p xs 1)).toNat+32 ≤ (data p xs 3).toNat := by
  have d := BankTable.bound tab (i:=1) (by omega)
  have next := BankRegion.ends tab (i:=1) (j:=3) (by omega) (by decide) (by omega)
  have offset := (BankTable.bound tab (i:=3) (by omega)).data
  change (dataPtr (accPtr p xs 1)).toNat+_ ≤ _ at next
  rw [data,offset,d.key]
  have off := d.data
  omega

end Program.LaneCashPlacementBounds
