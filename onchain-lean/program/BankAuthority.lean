import BankTable
import GovernRoot

namespace Program.BankAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}

abbrev row := BankTable.record

/-! Runtime address results must agree on acceptance at each lookup.
No authority success, signature flag or address validity is assumed. -/
structure Core (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  table : Table s p xs len
  id : BankWire.program s p xs len = e.runtime.clearing
  room : 160 ≤ s.stackSp.toNat
  cfg : Data xs 1 42
  dom : Data xs 2 82
  protocol : Derives e (BankTable.record s p xs 1) [[99,102,103]]
    (GovernLookup.protocolResult s (accPtr p xs 1) (OwnerPair.program p xs len))
  domain : ∀ t, GovernLookup.protocolKey (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t →
    Derives e (BankTable.record s p xs 2) [[100,111,109,97,105,110],field (BankTable.record s p xs 2) 10 2]
      (GovernLookup.domainResult t (accPtr p xs 2) (OwnerPair.program p xs len))

theorem linked (h : Core s p xs len e) :
    GovernRoot.Linked s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.program p xs len)
      e (BankTable.record s p xs 0) (BankTable.record s p xs 1) (BankTable.record s p xs 2) := by
  have signer := slot h.table (i := 0) (by have := h.cfg.index;omega)
  have pid := (BankLayout.instruction h.table.wire h.table.below).2.2
  rw [h.id] at pid
  exact ⟨h.room,pid,signer.info.marker,signer.signer,signer.info.address,
    BankTable.image h.table h.cfg,BankTable.image h.table h.dom,
    BankTable.size.trans h.cfg.width,BankTable.size.trans h.dom.width,h.protocol,h.domain⟩

end Program.BankAuthority
