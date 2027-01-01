import CancelRenewPage

namespace Program.CancelRenewFixed
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame compose after)
open AccountView (keyPtr dataPtr)
open CollectView (View Effect)
open CollectTable (input)
open CancelIsolatedIndex (cursor count rest)
open CancelIsolatedBank (position)
open CancelWalkBank (Tail)
open BankTable (descriptor record)
open BankWithdrawalTable (segment)
variable {s t u v w z post : SvmState} {p len ctx a i held : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {n m j : Nat} {used : List Key} {bits : Ptr} {ip : Raw}
variable {acc r l : Ptr} {raw rec layout : Raw} {e : Governance.Env}
open CancelRenewTable (Edit serialized)
open CancelMovementResult (Input)
open CancelGateInput (slots rows)
open Governance (field)
open CancelRenewPage (located window apart)
open CancelMovementPage (Service)
open CancelMovementBranch (target)

theorem aligned (size : rec.data.length = 124) (length : layout.data.length = 64)
    (ok : PlacementTickEntry.Aligned rec layout) : field rec 75 4 = field layout 42 4 := by
  have eq : decode (field rec 75 4) = decode (field layout 42 4) := ok.1
  have x := (Output.recover (field rec 75 4)).2
  have y := (Output.recover (field layout 42 4)).2
  rw [show (field rec 75 4).length = 4 by simp [field,size],eq] at x
  rw [show (field layout 42 4).length = 4 by simp [field,length]] at y
  exact x.symm.trans y

variable (h : Edit s w t p len i held xs)
include h

theorem postBank (room : 632 ≤ t.stackSp.toNat) (lo : w.stackSp.toNat ≤ ctx.toNat)
    (hi : ctx.toNat+424 ≤ 0x400000000) : BankObserved.Input t p xs len :=
  ⟨(serialized h).serialized,by rw [h.level];change _ ≤ 0x400000000;omega,by omega⟩

theorem unchanged (bank : BankObserved.Input t p xs len) (idx : j < xs.length) (fixed : j < 7) :
    BytesAt t (dataPtr (accPtr p xs j)) (record s p xs j).data := by
  have tab : BankTable.Table t p xs len := ⟨bank.wire,bank.low,h.bank.original⟩
  have bytes := (BankTable.slot tab idx).data
  rw [(serialized h).sameRecord j idx (by unfold CancelRenewTable.writes;omega)] at bytes
  exact bytes

theorem program (bank : BankObserved.Input t p xs len)
    (head : t.readU64 ctx = OwnerPair.program p xs len)
    (receiver : BankWire.program s p xs len = e.runtime.clearing) :
    Address.Stored (input t) (t.readU64 ctx) e.runtime.clearing := by
  have pid := (BankLayout.instruction (BankWithdrawalSlot.input bank) (Nat.le_refl _)).2.2
  have eq : BankWire.program (input t) p xs len = BankWire.program s p xs len :=
    (serialized h).program
  rw [head,← receiver,← eq]
  exact pid

end Program.CancelRenewFixed
