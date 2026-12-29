import BankSetupRisk
import BankRegion

namespace Program.BankSetupSpace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open GovernRoute

variable (tab : Table s p xs len)
include tab

/- Reserve space for the new record even when the old account has no
data. The ABI supplies this padding after each original account. -/
theorem growth (idx : i < xs.length) :
    (data p xs i).toNat+10240 ≤ (accPtr p xs (i+1)).toNat := by
  have orig := tab.original i idx
  have eq := (List.getElem?_eq_some_iff.mp (BankTable.member idx)).choose_spec
  have valid := tab.wire.slotsValid i idx
  rw [eq,ValidAccSlot,ite_eq_right (by simp [orig])] at valid
  have stride : 88 + 10240 ≤ (descriptor xs i).stride.toNat := by
    have bound := (accStride_bounds _ valid.2.2.2.2.2.2.2.2).1
    rw [show ABI.maxPermittedDataIncrease.toNat = 10240 by rfl] at bound
    rw [SerializedAccSpec.stride,ite_eq_right (by simp [orig])]
    omega
  have next := accOffsetNat_succ idx
  rw [eq] at next
  rw [BankRegion.offset tab idx,tab.wire.accPtr_toNat (Nat.le_of_lt idx),tab.wire.accPtr_toNat (k := i+1) idx]
  omega

theorem coin (idx : i < xs.length) :
    (accPtr p xs i + ABI.accLamportsOffset).toNat = (accPtr p xs i).toNat+72 := by
  have f := (BankLayout.slot tab.wire (BankTable.member idx) (tab.original _ idx)).2.2.2.2
  exact u64_add_ofNat_toNat_noWrap (k := 72) (by omega)

theorem pay (idx : i < xs.length) :
    s.stackSp.toNat ≤ (accPtr p xs i + ABI.accLamportsOffset).toNat := by
  rw [coin tab idx]
  exact Nat.le_trans tab.below (Nat.le_trans (bound tab idx).base (by omega))

theorem before (le : i ≤ j) (idx : j < xs.length) :
    (accPtr p xs i + ABI.accLamportsOffset).toNat+8 ≤ (data p xs j).toNat := by
  rw [coin tab (Nat.lt_of_le_of_lt le idx),BankRegion.offset tab idx]
  have := BankRegion.order tab le (Nat.le_of_lt idx)
  omega

theorem key (le : i ≤ j) (idx : j < xs.length) :
    (AccountView.keyPtr (accPtr p xs i)).toNat+32 ≤ (data p xs j).toNat := by
  rw [(bound tab (Nat.lt_of_le_of_lt le idx)).key,BankRegion.offset tab idx]
  have := BankRegion.order tab le (Nat.le_of_lt idx)
  omega

theorem boundary (le : i < j) (idx : j < xs.length) (width : n ≤ 10240) :
    (data p xs i).toNat+n ≤ (accPtr p xs j).toNat := by
  have head := growth tab (Nat.lt_trans le idx)
  have step := BankRegion.order tab (i := i+1) le (Nat.le_of_lt idx)
  omega

theorem separate (le : i < j) (idx : j < xs.length) (width : n ≤ 10240) :
    (data p xs i).toNat+n ≤ (data p xs j).toNat := by
  rw [BankRegion.offset tab idx]
  have := boundary tab le idx width
  omega

theorem message (idx : i < xs.length) (width : n ≤ 10240) :
    (data p xs i).toNat+n ≤ (OwnerPair.message p xs).toNat := by
  have last := (BankLayout.slot tab.wire (BankTable.member idx) (tab.original _ idx)).2.2.2.1
  have head := growth tab idx
  omega

end Program.BankSetupSpace
