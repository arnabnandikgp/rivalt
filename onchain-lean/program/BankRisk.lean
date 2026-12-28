import BankAccess
import GovernCommit

namespace Program.BankRisk
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority

structure Risk (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) : Prop where
  market : BankGate.Market s p xs 18 e
  count : xs.length = 6
  tag : (message s p xs 18).take 8 = [82,251,31,123,11,149,198,159]
  risk : Data xs 5 243
  derive : ∀ u, GovernGate.admitted s p xs 18 u →
    Derives e (row s p xs 5) (GovernRisk.seeds (row s p xs 2) (row s p xs 3))
      (GovernLookup.riskResult u (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 5) (OwnerPair.program p xs 18))
  room : 504 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot

theorem link (h : Risk s p xs e) :
    GovernRisk.Linked s p xs e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) (row s p xs 4) (row s p xs 5) (message s p xs 18) := by
  have tab := h.market.core.table
  exact ⟨BankGate.gate h.market,h.count,h.tag,BankTable.image tab h.risk,
    BankTable.size.trans h.risk.width,BankTable.next tab h.market.status h.risk.index,
    BankTable.tail tab h.risk,h.derive,h.room,tab.below,h.aligned,h.slot⟩

end Program.BankRisk
