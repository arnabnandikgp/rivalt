import CancelSealOrder

namespace Program.CancelSealPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (dataPtr)
open CancelGateInput (rows)
variable {s t w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {packed : Bool}
open CancelIsolatedBank (position)
open CancelClockLookup (depth)
variable {ctx : Ptr}
open CancelPriorStart (before)
open CancelClockLookup (order)
open CancelRenewTable (serialized)
variable {used : List Key} {a : Ptr}
open CancelRenewPosted (Posted changed)
variable {raw : Raw}
open CancelRenewPage (Slot)

def data (p : Ptr) (xs : List SerializedAccSpec) (j : Nat) := dataPtr (accPtr p xs j)

/-- All data in the order slot precedes every page and position, even
when a keeper has visited other suffix records before the final lookup. -/
theorem beforeTail (tab : BankTable.Table s p xs len) (slot : Slot t p xs raw a) :
    (data p xs 6).toNat + (BankTable.record s p xs 6).data.length ≤ (dataPtr a).toNat := by
  obtain ⟨j,lo,lt,_,rfl⟩ := slot
  have span := BankRegion.ends tab (i:=6) (j:=j) (by omega) (by omega) (by omega)
  rw [BankTable.size,(BankTable.bound tab lt).data]
  exact Nat.le_trans span (Nat.le_add_right ..)

variable (fixed : CancelGateInput.Input s p xs len e)
    (h : Posted s w p len ctx i xs e packed used)
include fixed h

theorem separated :
    (data p xs 4).toNat+1698 ≤ (data p xs 5).toNat ∧
    (data p xs 5).toNat+124 ≤ (data p xs 6).toNat ∧
    ctx.toNat+424 ≤ (data p xs 6).toNat := by
  have bound := BankRegion.ends h.edit.bank fixed.exec.index (j:=6) (by decide) (Nat.le_of_lt fixed.many)
  rw [fixed.exec.width] at bound
  have later : 6 < xs.length := fixed.many
  have low := CancelEntryBounds.low 6 (by decide) fixed
  have hi := h.context.movement.hi
  refine ⟨(CancelRenewBridge.margin fixed h).2.1,?_,Nat.le_trans hi low⟩
  unfold data
  rw [(BankTable.bound h.edit.bank later).data]
  exact Nat.le_trans bound (Nat.le_add_right ..)

omit fixed in
theorem postedBank : BankObserved.Input (changed s w p len i xs packed) p xs len :=
  ⟨(serialized h.edit).serialized,
    Nat.le_trans h.context.movement.view.lo (Nat.le_trans (Nat.le_add_right _ _) h.context.movement.hi),
    Nat.le_trans (by decide) h.context.depth⟩

theorem original :
    BytesAt (changed s w p len i xs packed) (data p xs 6) (rows s p xs).order.data :=
  CancelRenewFixed.unchanged h.edit (postedBank h) (j:=6) fixed.many (by decide)

end Program.CancelSealPage
