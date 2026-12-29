import BankAccess
import GovernCommit

namespace Program.BankRisk
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority

structure Risk (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  market : BankGate.Market s p xs len e
  wide : 18 ≤ len
  count : xs.length = 6
  tag : (message s p xs len).take 8 = [82,251,31,123,11,149,198,159]
  risk : Data xs 5 243
  derive : ∀ u, GovernGate.admitted s p xs len u →
    Derives e (row s p xs 5) (GovernRisk.seeds (row s p xs 2) (row s p xs 3))
      (GovernLookup.riskResult u (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 5) (OwnerPair.program p xs len))
  room : 504 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot

theorem link (h : Risk s p xs len e) :
    GovernRisk.Linked s p xs len e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) (row s p xs 4) (row s p xs 5) ((message s p xs len).take 18) := by
  have tab := h.market.core.table
  exact ⟨GovernGate.trim (BankGate.gate h.market) 18,
    by rw [List.length_take,message,length,Nat.min_eq_left (show 18 ≤ len.toNat from UInt64.le_iff_toNat_le.mp h.wide)],
    h.count,by rw [List.take_take];exact h.tag,BankTable.image tab h.risk,
    BankTable.size.trans h.risk.width,BankTable.next tab h.market.status h.risk.index,
    BankTable.tail tab h.risk,h.derive,h.room,tab.below,h.aligned,h.slot⟩

end Program.BankRisk
