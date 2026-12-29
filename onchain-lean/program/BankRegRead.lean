import BankRegSpace

namespace Program.BankRegRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}
open BankRegSpace
variable (h : Inputs s p xs len e kind) (sh : Shape xs (receiver s p xs len) len kind)
include h sh

omit h in
theorem enough : 8 < len.toNat := by
  have le := sh.fits.2
  exact Nat.lt_of_lt_of_le (by cases kind <;> decide) le

theorem rootRead (op : kind = .root)
    (yes : Register.layout (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t)
    (call : BankSetupMap.Call t w (accPtr p xs 0) (accPtr p xs 2) 34) :
    RegisterRootEntry.Readback w (slots p xs len) (row s p xs 1)
      (field8 (args s p xs len)) (shard (args s p xs len)) := by
  subst kind
  have tab := BankRegTree.table h.wire sh
  have count := arity sh
  have dst : 2 < xs.length := by omega
  have f := (RegisterGuard.layout (BankRegAuth.layout h sh rfl)).frame _ yes
  exact ⟨accountData tab f call (i := 1) dst (by decide),
    bodyBytes tab count f call (tag := RegisterRoot.tag) (by decide) rfl
      (by simp [RegisterRoot.payload,Wire.width]) (BankRegTerms.payload h.wire h.tag sh.fits),
    separate tab (i := 1) (n := 64) (by decide) dst (by decide),
    (gap tab count (n := 34) (by decide) (enough sh)).tail⟩

theorem childRead (op : kind = .child)
    (yes : Register.directory (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t)
    (call : BankSetupMap.Call t w (accPtr p xs 0) (accPtr p xs 2) 34) :
    RegisterChildWrite.Readback w (slots p xs len) (row s p xs 1)
      (field8 (args s p xs len)) (path (args s p xs len)) := by
  subst kind
  have tab := BankRegTree.table h.wire sh
  have count := arity sh
  have dst : 2 < xs.length := by omega
  have f := (RegisterGuard.directory (BankRegAuth.directory h sh (by intro bad;cases bad))).frame _ yes
  exact ⟨gap tab count (n := 34) (by decide) (enough sh),accountData tab f call (i := 1) dst (by decide),
    bodyBytes tab count f call (tag := RegisterChild.tag) (by decide) rfl
      (by simp [RegisterChild.payload,Wire.width]) (BankRegTerms.payload h.wire h.tag sh.fits)⟩

theorem pageRead (op : kind = .page)
    (yes : Register.directory (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t)
    (call : BankSetupMap.Call t w (accPtr p xs 0) (accPtr p xs 2) 4393)
    (room : 80 ≤ w.stackSp.toNat) :
    RegisterPageFinish.Readback w (slots p xs len) (row s p xs 1)
      (row s p xs 2) (page (args s p xs len)) := by
  subst kind
  have tab := BankRegTree.table h.wire sh
  have count := arity sh
  have dst : 2 < xs.length := by omega
  have f := (RegisterGuard.directory (BankRegAuth.directory h sh (by intro bad;cases bad))).frame _ yes
  have low := belowInput f call
  refine ⟨gap tab count (n := 4393) (by decide) (enough sh),accountData tab f call (i := 1) dst (by decide),
    bodyBytes tab count f call (tag := RegisterPage.tag) (by decide) rfl
      (by simp [Wire.width]) (BankRegTerms.payload h.wire h.tag sh.fits),
    BankRegSpace.key tab count f call,?_,BankSetupSpace.key tab (Nat.le_refl 2) dst,room,
    Nat.le_trans low (BankSetupSpace.pay tab (i := 1) (by omega)),
    Nat.le_trans low (BankSetupSpace.pay tab (i := 0) (by omega))⟩
  exact Nat.le_trans (boundary tab (i := 1) (by decide) dst (n := 34) (by decide))
    (by rw [slots,(bound tab dst).key];omega)

end Program.BankRegRead
