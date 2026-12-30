import BankSetupMap

namespace Program.BankSetupRegion
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankSetupSpace BankSetupMap GovernRoute
variable {space : Ptr} {k : Nat}
variable (tab : Table s p xs len)
include tab

theorem owner (idx : j < xs.length) :
    (AccountView.ownerPtr (accPtr p xs j)).toNat = (accPtr p xs j).toNat+40 := by
  have f := (BankLayout.slot tab.wire (BankTable.member idx) (tab.original _ idx)).2.2.2.2
  exact u64_add_ofNat_toNat_noWrap (k := 40) (by omega)

theorem beyond (idx : j < xs.length) (nz : 0 < j) :
    (accPtr p xs 0+ABI.accLamportsOffset).toNat + 8 ≤ (accPtr p xs j).toNat := by
  have pay := BankSetupSpace.before tab (Nat.le_refl 0) (Nat.lt_trans nz idx)
  exact Nat.le_trans pay (by simpa using boundary tab nz idx (n := 0) (by decide))

variable (f : Frame s t used)
    (call : Call t u (accPtr p xs 0) (accPtr p xs j) space)
include f call

omit tab in
theorem belowInput : u.stackSp.toNat ≤ s.stackSp.toNat :=
  Nat.le_trans call.stack (by have := f.level;omega)

theorem accountKey (idx : j < xs.length) (nz : 0 < i) (le : i < j) :
    Address.Stored u (AccountView.keyPtr (accPtr p xs i)) (row s p xs i).account.key := by
  have inside := Nat.lt_trans le idx
  have addr := keyAfter (slot tab inside).info.address f
  have first := beyond tab inside nz
  have stop := (bound tab inside).key
  have last := (bound tab inside).data
  have before := boundary tab le idx (n := 0) (by decide)
  unfold data at before
  have endAt := owner tab idx
  refine ⟨Nat.le_trans call.stack addr.above, BankSetupMap.read call addr.bytes addr.above
    (by omega) ?_⟩
  rw [width]
  omega

theorem accountData (idx : j < xs.length) (le : i < j) :
    BytesAt u (data p xs i) (row s p xs i).data := by
  have inside := Nat.lt_trans le idx
  have a := slot tab inside
  have high := Nat.le_trans tab.below a.high
  have lev := f.level
  have pre := OwnerScratch.keepInput a.data high (below f)
  refine BankSetupMap.read call pre (Nat.le_trans (by omega) high) (BankSetupSpace.before tab (Nat.zero_le _) inside) ?_
  rw [BankTable.size,owner tab idx]
  exact Nat.le_trans (BankRegion.ends tab inside le (Nat.le_of_lt idx)) (by omega)

end Program.BankSetupRegion
