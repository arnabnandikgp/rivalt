import BankFundRead

namespace Program.BankFundLinked
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace

open BankFundService
variable (body : Body xs (receiver s p xs len)) (h : BankFundService.Runtime s p xs len e keys)
    (sel : (BankWire.message s p xs len).take 8 = fundTag)
    (form : ObserveTerms.Form (args s p xs len) num)
include body h sel form

theorem readback (yes : auth (slots p xs len) s = .ok () t) (both : Both t v (slots p xs len)) :
    ObserveFundFinish.Readback v (slots p xs len) num e (row s p xs 4) (args s p xs len) := by
  have cnt := body.count
  have tab := (context body h).table
  have down : v.stackSp.toNat ≤ s.stackSp.toNat := by have := BankFundRead.depth body h yes both;omega
  have state := BankFundRead.rowImage body h yes both (by decide) (by decide) body.parents.2.state
  have gap {i j n : Nat} (lt : i < j) (idx : j < xs.length) (width : n ≤ 10240) :
      (GovernRoute.data p xs i).toNat+n ≤ (accPtr p xs j+ABI.accLamportsOffset).toNat := by
    rw [coin tab idx]
    exact Nat.le_trans (boundary tab lt idx width) (by omega)
  exact ⟨state.bytes,state.above,BankTable.size.trans body.parents.2.state.width,form,
    BankFundRead.afterCalls body h yes both (input h.serialized sel) (Nat.le_refl _),
    Nat.le_trans down (BankLayout.instruction tab.wire tab.below).1,
    Nat.le_trans down (pay tab (i := 0) (by omega)),
    BankSetupSpace.before tab (i := 0) (j := 5) (by decide) (by omega),
    gap (i := 5) (j := 6) (n := 243) (by decide) (by omega) (by decide),
    BankSetupSpace.before tab (i := 6) (j := 6) (by decide) (by omega),
    gap (i := 6) (j := 7) (n := 283) (by decide) (by omega) (by decide),
    BankSetupSpace.before tab (i := 7) (j := 7) (by decide) (by omega),
    BankSetupSpace.message tab (i := 7) (by omega) (n := 150) (by decide),
    fun _ => BankFundRead.clock body h yes both⟩

abbrev Linked (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len num : Ptr) (e : Env) :=
  ObserveFundEntry.Linked s p xs (slots p xs len) num e (row s p xs 0) (row s p xs 1)
    (row s p xs 2) (row s p xs 3) (row s p xs 4) (row s p xs 5) (row s p xs 6)
    (row s p xs 7) (row s p xs 8) (args s p xs len)

theorem link : Linked s p xs len num e := by
  have tab := (context body h).table
  have cnt := body.count
  have sz : s.readU64 (afterAccsPtr p xs) = len := tab.wire.ixLenEq
  exact ⟨by rw [sz];exact tab.wire,by rw [sz];exact wide form,cnt,by rw [sz],
    form,input h.serialized sel,admin (context body h) (by omega) body.parents,
    pay tab (i := 0) (by omega),BankSetupSpace.before tab (i := 0) (j := 6) (by decide) (by omega),
    fun _ => BankSetupRent.schedule,fun _ => BankFundBank.linked body h,
    fun _ _ => BankFundRead.snapshot body h,fun _ _ => readback body h sel form⟩

end Program.BankFundLinked
