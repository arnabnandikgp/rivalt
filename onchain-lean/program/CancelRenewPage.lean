import CancelRenewTable
import CancelArrivalReceipt

namespace Program.CancelRenewPage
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

def Slot (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (raw : Raw) (acc : Ptr) :=
  ∃ j, 7 ≤ j ∧ j < xs.length ∧ BankTable.record s p xs j = raw ∧ acc = accPtr p xs j

theorem selected (h : BankObserved.Input s p xs len) (fr : Frame s w n)
    (lo : w.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+424 ≤ 0x400000000)
    (start : w.readU64 (ctx+152) = accPtr p xs 7)
    (picked : TickVisit.Selected w ctx (rest s p xs) raw acc) : Slot s p xs raw acc := by
  obtain ⟨i,y,item,after,skip⟩ := picked
  have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have same : y.readU64 (ctx+152) = w.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => after.keep j (by omega))
  rw [same,start] at skip
  have small := (List.getElem?_eq_some_iff.mp item).1
  rw [CancelIsolatedIndex.length] at small
  have run := PlacementSeekWindow.advance h (compose fr after) (n:=i) (i:=7) rfl (by omega)
  rw [run] at skip
  cases skip
  have entry : (rest s p xs)[i.toNat]? = some (BankTable.record s p xs (7+i.toNat)) := by
    simp [rest,BankWithdrawalTable.segment,small]
  exact ⟨7+i.toNat,by omega,by omega,Option.some.inj (entry.symm.trans item),rfl⟩

theorem room (h : BankObserved.Input s p xs len) (tail : Tail xs keys)
    (slot : Slot s p xs raw acc) (sz : raw.data.length = 4393) :
    acc.toNat+4481 < 2^64 := by
  obtain ⟨j,lo,lt,rfl,rfl⟩ := slot
  have bound := (BankLayout.slot h.wire (BankTable.member lt) (tail.original j lo lt)).2.2.2.2
  rw [BankTable.size] at sz
  omega


/-- The page lookup occurs after rewriting the position. Its account
still follows the fixed tick record, independently of suffix order. -/
theorem apart (tab : BankTable.Table s p xs len) (slot : Slot t p xs raw acc)
    (width : (record s p xs 5).data.length = 124) :
    (dataPtr (accPtr p xs 5)).toNat+124 ≤ (dataPtr acc).toNat := by
  obtain ⟨j,lo,lt,_,rfl⟩ := slot
  have before := BankRegion.ends tab (i:=5) (j:=j) (by omega) (by omega) (by omega)
  rw [BankTable.size] at width
  rw [width] at before
  rw [(BankTable.bound tab lt).data]
  exact Nat.le_trans before (Nat.le_add_right _ _)

variable (h : Input w t ctx r a l ip layout held (rest t p xs) used)
    (bank : BankObserved.Input t p xs len)
    (start : t.readU64 (ctx+152) = accPtr p xs 7)
    (op : CancelMovement.prepare ctx a l t = .ok () v)
include h bank start op

theorem located (picked : TickVisit.Selected v ctx (rest t p xs) raw acc) :
    Slot t p xs raw acc := by
  have prep := CancelMovementMember.prepared (CancelMovementSlot.source h.source h.change)
    h.scale op
  have f := PlacementBefore.frame prep.built h.hi
  have step := PlacementMemberKeep.below f h.view.lo
  have lv := step.stack
  have low := h.view.lo
  have high := h.hi
  have off : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have kept : v.readU64 (ctx+152) = t.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => f.keep j (by omega) (.inl (by omega)))
  have fr : Frame (input t) v (0x400000000-v.stackSp.toNat) :=
    ⟨by change _ = 0x400000000;omega,
      fun j ge => step.keep j (by change 0x400000000 ≤ _ at ge;omega),step.quiet⟩
  have post : BankObserved.Input (input t) p xs len :=
    ⟨BankWithdrawalSlot.input bank,Nat.le_refl _,by change 248 ≤ 0x400000000;decide⟩
  have chosen : TickVisit.Selected v ctx (rest (input t) p xs) raw acc := picked
  have loc := selected post fr (by omega) high (kept.trans start) chosen
  obtain ⟨j,lo,lt,eq,pos⟩ := loc
  exact ⟨j,lo,lt,eq,pos⟩

theorem window (suffix : Tail xs keys) :
    CancelMovementPage.Window v ctx (rest t p xs) := by
  intro raw acc size picked _
  exact room bank suffix (located h bank start op picked) size

end Program.CancelRenewPage
