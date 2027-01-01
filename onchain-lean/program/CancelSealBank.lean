import CancelSealWrites

namespace Program.CancelSealBank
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
open CancelSealPage (data original)
open CancelSealArrival (Start)
open CancelSealArrival (Movement)
variable {j : Ptr}
open CancelSealWrites (Outside membership writes)

variable (got : Reached s t u p len height tail xs e packed)
    (h : Posted s w p len ctx i xs e packed used)
    (start : Start s w p len ctx i xs packed)
    (move : Movement s w d z p len ctx i xs e packed used g)
    (bump : Bumped z y (data p xs 4) (data p xs 5) (position s p xs i)
      (rows s p xs).ma (rows s p xs).exec (rows s p xs).layout g)
    (out : Output s y post p len i xs e packed)
include got h start move bump out

theorem preserved :
    BankRetain.Preserved (input s) post p xs len (writes s p i xs e) := by
  have fixed := got.fixed.bank.input
  have bank : BankObserved.Input s p xs len := ⟨fixed.wire,fixed.low,h.edit.initial⟩
  have tab : BankTable.Table (input s) p xs len :=
    ⟨BankWithdrawalSlot.input bank,Nat.le_refl _,h.edit.bank.original⟩
  have ready := CancelSealArrival.preserved fixed h start move bump
  apply BankRetain.preserve tab
  intro j ge free
  have high : 0x400000000 ≤ j.toNat := ge
  have cut : Outside s p i xs e j := free
  have parent := cut 4 fixed.ma.index (.inl rfl)
  have recFree := cut 5 fixed.exec.index (.inr (.inl rfl))
  rw [fixed.ma.width] at parent
  rw [fixed.exec.width] at recFree
  have orderFree : ¬inSpanNat (data p xs 6) (rows s p xs).order.data.length j := by
    change ¬inSpanNat _ (BankTable.record s p xs 6).data.length _
    rw [BankTable.size]
    exact cut 6 fixed.many (.inr (.inr (.inl rfl)))
  have level := move.effect.level
  have low := h.context.movement.view.lo
  have top := h.context.movement.hi
  have below : y.stackSp.toNat ≤ j.toNat := by rw [bump.effect.level];omega
  have last := CancelSealSignal.kept out ready.order (CancelSealOrder.length got) below orderFree
  have after := bump.effect.keep j (by unfold inSpanNat at recFree;omega)
    (by unfold inSpanNat at parent;omega)
  have previous := membership h start move cut fixed high
  exact last.trans (after.trans previous)

theorem bank (quiet : traceOf w = traceOf s) :
    BankRetain.Preserved (input s) post p xs len (writes s p i xs e) ∧
    traceOf post = traceOf (OwnerTriple.logged s (CancelSealSignal.events s p len i xs e packed g)) :=
  ⟨preserved got h start move bump out,CancelSealSignal.trace h quiet move bump out⟩

end Program.CancelSealBank
