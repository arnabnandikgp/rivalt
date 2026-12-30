import BankListingSigned
import CreateDomainEntry

namespace Program.BankDomainArea
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateDomainFlow (Slots Trace dom vault ledger total)
open CreateDomainRoute (root)
open CreateDomainLookup (buf domArgs authArgs vaultArgs cashArgs)
open CreateDomainHost
variable {v w z post : SvmState} {db ab vb lb b : UInt8} {n q pid : Ptr} {used k : Nat} {x : Slots}

theorem domArea (room : 160 ≤ s.stackSp.toNat) (msg : Ptr) :
    BankRegSearch.Area s (domArgs s msg) (buf s) := by
  let p := buf s
  have top : p.toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  have start : OwnerScratch.Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have tag := OwnerScratch.writeWord start 145 0x6e69616d6f64
    (by change p.toNat+145+8 ≤ _;omega)
  have a0 := OwnerScratch.writePair tag 0 (p+145) 6
    (by change p.toNat+0+16 ≤ _;omega)
  have a1 := OwnerScratch.writePair a0 16 (msg+8) 2
    (by change p.toNat+16+16 ≤ _;omega)
  exact ⟨a1,by change p.toNat+152 ≤ _;omega,rfl⟩

theorem cashArea (room : 160 ≤ s.stackSp.toNat) (msg : Ptr) :
    BankRegSearch.Area s (cashArgs s msg) (buf s) := by
  let p := buf s
  have top : p.toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  have start : OwnerScratch.Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have tag := RegisterLookup.writeFour start 145 0x68736163
    (by change p.toNat+145+4 ≤ _;omega)
  have h158 := CashVaultBuffer.writeHalf tag 158 0 (by change p.toNat+158+2 ≤ _;omega)
  have a0 := OwnerScratch.writePair h158 0 (p+145) 4
    (by change p.toNat+0+16 ≤ _;omega)
  have a1 := OwnerScratch.writePair a0 16 (msg+8) 2
    (by change p.toNat+16+16 ≤ _;omega)
  have a2 := OwnerScratch.writePair a1 32 (p+158) 2
    (by change p.toNat+32+16 ≤ _;omega)
  exact ⟨a2,by change p.toNat+152 ≤ _;omega,rfl⟩

theorem authArea (room : 160 ≤ s.stackSp.toNat) (msg : Ptr) :
    BankRegSearch.Area s (authArgs s msg) (buf s) := by
  let p := buf s
  have top : p.toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  have start : OwnerScratch.Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have tag := OwnerScratch.writeWord start 145 0x75615f746c756176
    (by change p.toNat+145+8 ≤ _;omega)
  have h153 := CashVaultBuffer.writeHalf tag 153 0x6874 (by change p.toNat+153+2 ≤ _;omega)
  have h158 := CashVaultBuffer.writeHalf h153 158 0 (by change p.toNat+158+2 ≤ _;omega)
  have a0 := OwnerScratch.writePair h158 0 (p+145) 10
    (by change p.toNat+0+16 ≤ _;omega)
  have a1 := OwnerScratch.writePair a0 16 (msg+8) 2
    (by change p.toNat+16+16 ≤ _;omega)
  have a2 := OwnerScratch.writePair a1 32 (p+158) 2
    (by change p.toNat+32+16 ≤ _;omega)
  exact ⟨a2,by change p.toNat+152 ≤ _;omega,rfl⟩

theorem vaultArea (room : 160 ≤ s.stackSp.toNat) (mint msg : Ptr) :
    BankRegSearch.Area s (vaultArgs s mint msg) (buf s) := by
  let p := buf s
  have top : p.toNat+160 = s.stackSp.toNat := BankSetupSearch.level room
  have start : OwnerScratch.Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have tag := OwnerScratch.writeWord start 145 0x746c756176
    (by change p.toNat+145+8 ≤ _;omega)
  have h158 := CashVaultBuffer.writeHalf tag 158 0 (by change p.toNat+158+2 ≤ _;omega)
  have a0 := OwnerScratch.writePair h158 0 (p+145) 5
    (by change p.toNat+0+16 ≤ _;omega)
  have a1 := OwnerScratch.writePair a0 16 (msg+8) 2
    (by change p.toNat+16+16 ≤ _;omega)
  have a2 := OwnerScratch.writePair a1 32 (p+158) 2
    (by change p.toNat+32+16 ≤ _;omega)
  have a3 := OwnerScratch.writePair a2 48 (AccountView.keyPtr mint) 32
    (by change p.toNat+48+16 ≤ _;omega)
  exact ⟨a3,by change p.toNat+152 ≤ _;omega,rfl⟩

end Program.BankDomainArea
