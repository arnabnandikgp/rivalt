import BankAuthority
import GovernGate

namespace Program.BankGate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority

structure Market (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  core : Core s p xs len e
  market : Data xs 3 83
  status : Data xs 4 51
  space : 248 ≤ s.stackSp.toNat
  marketMatch : ∀ t, root p xs len s = .ok () t →
    Derives e (row s p xs 3) [[109,97,114,107,101,116],field (row s p xs 3) 42 4]
      (GovernLookup.marketResult t (accPtr p xs 3) (OwnerPair.program p xs len))
  stateMatch : ∀ t u, root p xs len s = .ok () t →
    GovernLookup.marketKey (accPtr p xs 3) (OwnerPair.program p xs len) t = .ok () u →
    Derives e (row s p xs 4) [[109,115,116,97,116,101],field (row s p xs 3) 42 4]
      (GovernMarket.stateResult u (t.stackSp-88) (accPtr p xs 4) (OwnerPair.program p xs len))

theorem gate (h : Market s p xs len e) :
    GovernGate.Linked s p xs len e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) (row s p xs 4) (message s p xs len) := by
  have tab := h.core.table
  exact ⟨tab.wire,Nat.le_of_eq (length ..),(BankLayout.instruction tab.wire tab.below).2.1,h.space,
    linked h.core,BankTable.image tab h.market,BankTable.image tab h.status,
    BankTable.size.trans h.market.width,BankTable.size.trans h.status.width,
    BankTable.next tab h.market h.status.index,BankTable.tail tab h.status,
    h.marketMatch,h.stateMatch⟩

end Program.BankGate
