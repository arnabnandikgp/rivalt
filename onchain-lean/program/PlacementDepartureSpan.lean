import PlacementDeparturePage
import BankRegion

namespace Program.PlacementDepartureSpan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr)
open CollectTable (input)
open CollectView (View)
open CollectSequence (bind refused)
open BankReleaseMark (Mark)
open PlacementMemberDecision (kind Built)
open PlacementSite (Data origin site Admitted)
open PlacementSiteRuntime (Bank)
open TickPriorPage (loaded)
open TickOldCell (saved)
open Venue.Release (leg)
variable {s t u v w z : SvmState} {p len ctx r a l acc : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {rec layout raw ip : Raw} {k : Key} {prior : List Key} {n : Nat}
    {loc : Venue.Tick.Location} {x : Venue.Tick.Member}

open PlacementSite (shard)
open PlacementPageSlot (Slot)
open TickCell (entry occupied)
open PlacementSiteRead (Receipt)
open PlacementSitePass (Rule Outcome)
open PlacementDepartureStamp (Stamp)

open PlacementDeparturePage (Match)
open PlacementChosen (Chosen cursor)
open PlacementTickPass (position)
variable {height i mask : Ptr}

open BankTable (descriptor)

structure Span (p len : Ptr) (xs : List SerializedAccSpec) (acc : Ptr) (size : Nat) : Prop where
  high : 0x400000000 ≤ (dataPtr acc).toNat
  record : (dataPtr (slots p xs len).exec).toNat+124 ≤ (dataPtr acc).toNat
  order : (dataPtr (slots p xs len).order).toNat+6349 ≤ (dataPtr acc).toNat
  message : (dataPtr acc).toNat+size ≤ (OwnerPair.message p xs).toNat
  fits : (dataPtr acc).toNat+size < 2^64

theorem selected (chosen : Chosen s p xs e i ip) : Slot s p xs ip (cursor p xs i) := by
  have item := chosen.2.1
  have small := (List.getElem?_eq_some_iff.mp item).1
  rw [PlacementBankTail.length] at small
  have entry : (rest s p xs)[i.toNat]? = some (BankTable.record s p xs (10+i.toNat)) := by
    simp [rest,BankWithdrawalTable.segment,small]
  exact ⟨10+i.toNat,by omega,by omega,Option.some.inj (entry.symm.trans item),rfl⟩

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
include h ready tail

theorem table : BankTable.Table s p xs len :=
  ⟨h.bank.wire,h.bank.low,(PlacementBankTail.witness ready tail).original⟩

theorem span (atSlot : Slot s p xs raw acc) (sz : raw.data.length = n) :
    Span p len xs acc n := by
  obtain ⟨j,lo,hi,rfl,rfl⟩ := atSlot
  rw [BankTable.size] at sz
  have tab := table h ready tail
  have ex : (descriptor xs 8).dataLen.toNat = 124 := (PlacementRawEntry.input h ready.1).exec.width
  have dest : (descriptor xs 9).dataLen.toNat = 6349 := by
    rw [← BankTable.size (s:=s) (p:=p)]
    exact ready.2.2.2.2.2
  have exec := BankRegion.ends tab (i:=8) (j:=j) (by omega) (by omega) (by omega)
  have order := BankRegion.ends tab (i:=9) (j:=j) (by omega) (by omega) (by omega)
  have loc := BankTable.bound tab hi
  have low : 0x400000000 ≤ (accPtr p xs j).toNat := loc.base
  have pos := loc.data
  rw [ex] at exec
  rw [dest] at order
  have last := BankTable.tail tab (i:=j) (n:=n) ⟨hi,sz,tail.passive j lo hi⟩
  refine ⟨by omega,Nat.le_trans exec (by omega),Nat.le_trans order (by omega),last,?_⟩
  exact Nat.lt_of_le_of_lt last (OwnerPair.message p xs).toNat_lt

theorem apart (chosen : Chosen s p xs e i ip)
    (page : Match s p xs e ip rec layout raw acc) :
    (position p xs i).toNat+157 ≤ (dataPtr acc).toNat ∨
      (dataPtr acc).toNat+4393 ≤ (position p xs i).toNat := by
  have ipSize : ip.data.length = 157 := chosen.2.2.2.2.2.1
  have size := page.width
  have slot := page.slot
  have loc := selected chosen
  obtain ⟨j,_,hj,eq,rfl⟩ := slot
  obtain ⟨m,_,hm,sel,addr⟩ := loc
  rw [← eq,BankTable.size] at size
  rw [← sel,BankTable.size] at ipSize
  have tab := table h ready tail
  rw [position,addr]
  have off := (BankTable.bound tab hj).data
  have other := (BankTable.bound tab hm).data
  rcases Nat.lt_trichotomy m j with lt | rfl | gt
  · have sep := BankRegion.ends tab hm lt (Nat.le_of_lt hj)
    rw [ipSize] at sep
    exact .inl (Nat.le_trans sep (by omega))
  · omega
  · have sep := BankRegion.ends tab hj gt (Nat.le_of_lt hm)
    rw [size] at sep
    exact .inr (Nat.le_trans sep (by omega))

end Program.PlacementDepartureSpan
