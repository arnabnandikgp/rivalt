import BankGate
import GovernRenew

namespace Program.BankAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority

structure Role (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  core : Core s p xs len e
  wide : 16 ≤ len
  count : xs.length = 4
  tag : (message s p xs len).take 8 = [36,223,162,98,168,209,75,151]
  role : Data xs 3 88
  derive : ∀ t, root p xs len s = .ok () t →
    Derives e (row s p xs 3) (GovernAccess.seeds (row s p xs 2) (row s p xs 3))
      (GovernLookup.roleResult t (accPtr p xs 2) (accPtr p xs 3) (OwnerPair.program p xs len))
  room : 336 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

theorem link (h : Role s p xs len e) :
    GovernAccess.Linked s p xs len e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) ((message s p xs len).take 16) := by
  have tab := h.core.table
  have ix := BankLayout.instruction tab.wire tab.below
  exact ⟨tab.wire,h.wide,h.count,
    by rw [List.length_take,message,length,Nat.min_eq_left (show 16 ≤ len.toNat from UInt64.le_iff_toNat_le.mp h.wide)],
    by rw [List.take_take];exact h.tag,GovernGate.takeBytes ix.2.1 16,ix.1,linked h.core,
    BankTable.image tab h.role,BankTable.size.trans h.role.width,h.derive,
    h.room,tab.below,h.aligned,h.now⟩

end Program.BankAccess
