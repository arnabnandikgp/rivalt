import BankGate
import GovernRenew

namespace Program.BankAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority

structure Role (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) : Prop where
  core : Core s p xs 16 e
  count : xs.length = 4
  tag : (message s p xs 16).take 8 = [36,223,162,98,168,209,75,151]
  role : Data xs 3 88
  derive : ∀ t, root p xs 16 s = .ok () t →
    Derives e (row s p xs 3) (GovernAccess.seeds (row s p xs 2) (row s p xs 3))
      (GovernLookup.roleResult t (accPtr p xs 2) (accPtr p xs 3) (OwnerPair.program p xs 16))
  room : 336 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

theorem link (h : Role s p xs e) :
    GovernAccess.Linked s p xs e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) (message s p xs 16) := by
  have tab := h.core.table
  have ix := BankLayout.instruction tab.wire tab.below
  exact ⟨tab.wire,h.count,length ..,h.tag,ix.2.1,ix.1,linked h.core,
    BankTable.image tab h.role,BankTable.size.trans h.role.width,h.derive,
    h.room,tab.below,h.aligned,h.now⟩

end Program.BankAccess
