import CancelRenewFixed

namespace Program.CancelRenewInput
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
open CancelRenewFixed (postBank unchanged program aligned)

def Answers (t : SvmState) (ctx p i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (ip rec layout : Raw) :=
  target ip = 1 → ∀ v, CancelMovement.prepare ctx (dataPtr (cursor p xs i))
    (dataPtr (accPtr p xs 3)) t = .ok () v →
      Service v ctx (dataPtr (accPtr p xs 5)) e ip rec layout

def Context (s w t : SvmState) (p ctx i held : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (used : List Key) :=
  CancelArrivalInput.Input w t ctx (dataPtr (accPtr p xs 5)) (dataPtr (cursor p xs i))
    (dataPtr (accPtr p xs 3)) e (position s p xs i) (rows s p xs).exec (rows s p xs).layout
      held (rest t p xs) used

theorem derived (h : Edit s w t p len i held xs)
    (fixed : CancelGateInput.Input s p xs len e) (suffix : Tail xs keys)
    (ready : CancelPriorReceipt.Accepted (position s p xs i) (rows s p xs).exec (rows s p xs).layout)
    (source : BytesAt w (dataPtr (cursor p xs i)) (position s p xs i).data)
    (change : CancelSlot.change (dataPtr (cursor p xs i)+53) held w = .ok () t)
    (view : View w ctx (rest s p xs) used)
    (hi : ctx.toNat+424 ≤ 0x400000000) (depth : 632 ≤ w.stackSp.toNat)
    (pid : w.readU64 ctx = OwnerPair.program p xs len)
    (start : w.readU64 (ctx+152) = accPtr p xs 7)
    (answer : Answers t ctx p i xs e (position s p xs i) (rows s p xs).exec (rows s p xs).layout) :
    Context s w t p ctx i held xs e used := by
  have room : 632 ≤ t.stackSp.toNat := by rw [h.level];exact depth
  have bank := postBank h room view.lo hi
  have high : 0x400000000 ≤ (dataPtr (cursor p xs i)).toNat :=
    (BankTable.slot h.bank h.index).high
  have data := unchanged h bank fixed.exec.index (by decide)
  have lay := unchanged h bank fixed.layout.index (by decide)
  have im := CancelGateInput.images fixed
  have size : (record s p xs 5).data.length = 124 := im.execSize
  have width : (record s p xs 3).data.length = 64 := im.layoutSize
  have top := data.fits
  have endAt := lay.fits
  rw [size] at top
  rw [width] at endAt
  have higher := CancelEntryBounds.low 5 (by decide) fixed
  have low := CancelEntryBounds.low 3 (by decide) fixed
  have renewed := CancelRenewTable.renewed h suffix view start high (by omega)
  have atStart : t.readU64 (ctx+152) = accPtr p xs 7 :=
    (CancelRenewTable.words h view high 152 (by decide)).trans start
  have head : t.readU64 ctx = OwnerPair.program p xs len := by
    have keep := CancelRenewTable.words h view high 0 (by decide)
    rw [show UInt64.ofNat 0 = (0:Ptr) by rfl,UInt64.add_zero] at keep
    exact keep.trans pid
  have motion : Input w t ctx (dataPtr (accPtr p xs 5)) (dataPtr (cursor p xs i))
      (dataPtr (accPtr p xs 3)) (position s p xs i) (rows s p xs).layout held (rest t p xs) used :=
    ⟨⟨source,h.width,ready.1.1,by omega,view.lo,by omega⟩,change,
      OwnerRead.wordAt lay 46 (by omega),renewed,hi,by omega,by omega,top⟩
  refine ⟨motion,data,size,room,OwnerRead.wordAt lay 56 (by omega),by omega,endAt,?_,?_⟩
  · intro live
    refine ⟨program h bank head fixed.receiver,data,higher,size,
      aligned size width ready.1.2.2,?_⟩
    intro v prep
    exact ⟨answer live v prep,window motion bank atStart prep suffix⟩
  · intro v raw acc prep picked _
    exact apart h.bank (located motion bank atStart prep picked) size

end Program.CancelRenewInput
