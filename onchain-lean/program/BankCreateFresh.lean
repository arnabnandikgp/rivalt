import BankCreateRoute
import BankRegSearch

namespace Program.BankCreateFresh
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

/-- Slot evidence before any rent is charged, obtained from a successful
fresh-account check, including when the caller did not start with a table. -/
structure Slots (xs : List SerializedAccSpec) (i j : Nat) : Prop where
  payer : (descriptor xs 0).isDup = false
  dst : (descriptor xs i).isDup = false
  sys : (descriptor xs j).isDup = false

def Valid (xs : List SerializedAccSpec) (i j : Nat) :=
  Slots xs i j ∧ (descriptor xs i).lamports = 0

abbrev Linked (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i j : Nat) (amount : UInt64) :=
  CreateFresh.Linked s (accPtr p xs 0) (accPtr p xs i) (accPtr p xs j)
    (row s p xs 0) (row s p xs i) (row s p xs j) amount

variable (h : BankObserved.Input s p xs len) (idx : i < xs.length) (sys : j < xs.length)
include h idx sys

theorem linked (slots : Slots xs i j) :
    Linked s p xs i j (descriptor xs i).lamports := by
  have a := (BankSlot.setup h.wire h.low (member (by omega : 0 < xs.length)) slots.payer).1
  have b := (BankSlot.setup h.wire h.low (member idx) slots.dst).1
  have y := (BankSlot.setup h.wire h.low (member sys) slots.sys).1
  exact ⟨a.info,b.info,y.info,a.signer,a.writable,b.writable,y.executable,b.executable,
    b.balance,by rw [BankTable.size];exact UInt64.toNat_lt _⟩

theorem fresh (valid : Valid xs i j) : Linked s p xs i j 0 :=
  valid.2 ▸ linked h idx sys valid.1

theorem required (ok : Create.fresh (accPtr p xs 0) (accPtr p xs i) (accPtr p xs j) s = .ok () t) :
    Valid xs i j ∧ t = s := by
  have slots : Slots xs i j := by
    simp only [Create.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
      requireSigner_ok_iff,requireWritable_ok_iff] at ok
    obtain ⟨_,⟨a,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨b,rfl⟩,_,⟨_,rfl⟩,_,⟨c,rfl⟩,_⟩ := ok
    exact ⟨BankShape.original (BankDescriptor.valid h (by omega : 0 < xs.length)) a,
      BankShape.original (BankDescriptor.valid h idx) b,
      BankShape.original (BankDescriptor.valid h sys) c⟩
  obtain ⟨ready,eq⟩ := (CreateFresh.fresh (linked h idx sys slots)).mp ok
  exact ⟨⟨slots,ready.2.2.2.1⟩,eq⟩

end Program.BankCreateFresh
