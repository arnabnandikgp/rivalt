import CancelOncePosition

namespace Program.CancelOnceRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open CollectTable (input)
open CancelEntryReached (Reached)
variable {s t u w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr} {packed : Bool}
open CancelIsolatedBank (position)
variable {z post : SvmState} {ctx : Ptr}
open CancelClockLookup (order)
variable {used : List Key} {layout : Raw}
open CancelRenewPosted (Posted)
variable {d y : SvmState} {g : Nat}
open CancelRenewSequence (Bumped)
variable {ma : Raw}
open CancelSealOrder (Output)
open CancelSealPage (data)
open CancelSealArrival (Start)
open CancelSealArrival (Movement)
variable {j : Ptr}
open AccountView (dataPtr)
open CancelIsolatedIndex (cursor)
open CancelSealPage (beforeTail separated)
open BankTable (descriptor)
open CancelRenewPosted (charge)
open CancelMovementSlot (changed count)

variable (h : Posted s w p len ctx i xs e packed used)
    (start : Start s w p len ctx i xs packed)
    (move : Movement s w d z p len ctx i xs e packed used g)
include h start move

theorem readback (got : Reached s t u p len height tail xs e packed)
    (bump : Bumped z y (data p xs 4) (data p xs 5) (position s p xs i)
      (rows s p xs).ma (rows s p xs).exec (rows s p xs).layout g)
    (out : Output s y post p len i xs e packed) :
    position post p xs i = changed (position s p xs i) (charge s p len xs packed) := by
  have fixed := got.fixed.bank.input
  have ready := CancelSealArrival.preserved fixed h start move bump
  have tab := h.edit.bank
  have index := h.edit.index
  have span : (data p xs 6).toNat + (rows s p xs).order.data.length ≤
      (dataPtr (cursor p xs i)).toNat :=
    beforeTail tab (t:=s) (raw:=position s p xs i) ⟨_,by omega,index,rfl,rfl⟩
  obtain ⟨parent,sep,high⟩ := separated fixed h
  have fit : (data p xs 5).toNat+124 ≤ 2^64 := h.context.movement.endAt
  have pos : (data p xs 5+81).toNat = (data p xs 5).toNat+81 :=
    u64_add_ofNat_toNat_noWrap (k:=81) (by omega)
  have width := (CancelMovementSlot.preserved h.edit.width (charge s p len xs packed)).1
  have sz := width.trans (h.edit.width.symm.trans (show (position s p xs i).data.length =
    (descriptor xs (7+i.toNat)).dataLen.toNat from BankTable.size))
  apply BankCashImage.updated (s:=s) _ sz
  apply FundEvent.move h.edit.update.data
  intro j lo hi
  rw [width] at hi
  have last := CancelSealSignal.kept out ready.order (CancelSealOrder.length got)
    (j:=j) (by have := ready.above;omega)
    (by unfold inSpanNat;unfold data at span;omega)
  have second := bump.effect.keep j (.inr (by omega)) (.inr (by omega))
  have first := move.effect.keep j (by omega) (by unfold inSpanNat;omega)
    (fun live => CancelOncePosition.untouched h start move live lo hi)
  exact last.trans (second.trans first)

theorem current (got : Reached s t u p len height tail xs e packed)
    (bump : Bumped z y (data p xs 4) (data p xs 5) (position s p xs i)
      (rows s p xs).ma (rows s p xs).exec (rows s p xs).layout g)
    (out : Output s y post p len i xs e packed) :
    CancelMovementSlot.count (position post p xs i)+1 = CancelMovementSlot.count (position s p xs i) := by
  rw [readback h start move got bump out]
  exact (CancelMovementSlot.slot h.context.movement.source.data
    h.edit.width h.context.movement.change).2.1

end Program.CancelOnceRead
