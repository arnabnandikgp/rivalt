import PlacementTickStable

namespace Program.PlacementPageSlot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open TickOldCell (saved)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open Governance (field)
variable {s t u v w z : SvmState} {p len height ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location}

def Slot (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (raw : Raw) (acc : Ptr) :=
  ∃ j, 10 ≤ j ∧ j < xs.length ∧ BankTable.record s p xs j = raw ∧ acc = accPtr p xs j

theorem selected (h : BankObserved.Input s p xs len) (fr : Frame s w n)
    (lo : w.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+424 ≤ 0x400000000)
    (start : w.readU64 (ctx+152) = accPtr p xs 10)
    (picked : TickVisit.Selected w ctx (rest s p xs) raw acc) : Slot s p xs raw acc := by
  obtain ⟨i,y,item,after,skip⟩ := picked
  have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have same : y.readU64 (ctx+152) = w.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => after.keep j (by omega))
  rw [same,start] at skip
  have small := (List.getElem?_eq_some_iff.mp item).1
  rw [PlacementBankTail.length] at small
  have run := PlacementSeekWindow.advance h (compose fr after) (n:=i) (i:=10) rfl (by omega)
  rw [run] at skip
  cases skip
  have entry : (rest s p xs)[i.toNat]? = some (BankTable.record s p xs (10+i.toNat)) := by
    simp [rest,BankWithdrawalTable.segment,small]
  exact ⟨10+i.toNat,by omega,by omega,Option.some.inj (entry.symm.trans item),rfl⟩

theorem room (h : BankObserved.Input s p xs len) (tail : Tail xs keys)
    (slot : Slot s p xs raw acc) (sz : raw.data.length = 4393) :
    acc.toNat+4481 < 2^64 := by
  obtain ⟨j,lo,lt,rfl,rfl⟩ := slot
  have bound := (BankLayout.slot h.wire (BankTable.member lt) (tail.original j lo lt)).2.2.2.2
  rw [BankTable.size] at sz
  omega

end Program.PlacementPageSlot
