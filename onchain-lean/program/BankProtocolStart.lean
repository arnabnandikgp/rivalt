import BankCreateFresh
import CreateSettle

namespace Program.BankProtocolStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateFresh BankWire BankSetupMap CreateProtocol
open BankObserved (initial)

def Shape (xs : List SerializedAccSpec) (len : Ptr) :=
  Fits xs len .protocol ∧ Valid xs 1 2

theorem unique (sh : Shape xs len) : BankOriginal.Unique xs := by
  have cnt : xs.length = 3 := sh.1.1
  intro i hi
  have rank : i = 0 ∨ i = 1 ∨ i = 2 := by omega
  rcases rank with rfl|rfl|rfl
  · exact sh.2.1.payer
  · exact sh.2.1.dst
  · exact sh.2.1.sys

theorem area (room : 160 ≤ s.stackSp.toNat) :
    BankRegSearch.Area s (args s) (buf s) := by
  have top : (buf s).toNat + 160 ≤ s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
    omega
  have start : OwnerScratch.Below s {s with stackSp := buf s} (buf s) := ⟨rfl,fun _ _ => rfl⟩
  have word := RegisterLookup.writeFour start 145 0x676663
    (by change (buf s).toNat+145+4 ≤ _;omega)
  exact ⟨OwnerScratch.writePair word 0 (buf s+145) 3
    (by change (buf s).toNat+0+16 ≤ _;omega),by omega,rfl⟩

abbrev opened (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (b : UInt8) :=
  CreateSingle.Opened s (args s) w (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (OwnerPair.program p xs len) (buf s) 1 42 b

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  wire : BankObserved.Input s p xs len
  tag : Selector s p xs len .protocol
  id : program s p xs len = e.runtime.clearing
  canonical : BankAlias.Canonical xs keys
  service : Shape xs len →
    BankRegSearch.Service s (args s) (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (OwnerPair.program p xs len) (buf s) 1 42 e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      [Creation.seed "cfg"]
  frame : Shape xs len → ∀ b w, opened s w p xs len b →
    Call s w (accPtr p xs 0) (accPtr p xs 1) 42

variable (h : Context s p xs len e keys)
include h

theorem required (ok : CreateWire.entry p s = .ok () t) : Shape xs len := by
  have fits := BankCreateExtra.required h.wire h.tag ok
  have size : xs.length = 3 := fits.1
  rw [route h.wire h.tag fits] at ok
  simp only [body,CreateProtocol.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,paid,_⟩ := ok
  exact ⟨fits,(BankCreateFresh.required h.wire (by omega : 1 < xs.length)
    (by omega : 2 < xs.length) paid).1⟩

variable (sh : Shape xs len)
include sh

theorem table : Table s p xs len := ⟨h.wire.wire,h.wire.low,unique sh⟩

theorem link : CreateReceipt.Mapping s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (OwnerPair.program p xs len) e (row s p xs 0) (row s p xs 1) (row s p xs 2) := by
  have size : xs.length = 3 := sh.1.1
  have room : 160 ≤ s.stackSp.toNat := Nat.le_trans (by decide) h.wire.room
  have input := fresh h.wire (by omega : 1 < xs.length) (by omega : 2 < xs.length) sh.2
  have m := BankRegSearch.mapping h.wire input (h.service sh) (initial s) rfl (area room) (by decide)
  exact ⟨input,room,BankSetupSpace.key (table h sh) (Nat.zero_le 1) (by omega),
    m.derives,m.image,m.schedule,m.bank⟩

end Program.BankProtocolStart
