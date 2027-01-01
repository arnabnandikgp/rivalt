import CancelPagePostRead

namespace Program.CancelPagePostRepeat
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelPagePostImage (after closed)
open CancelPagePostResult (Posted)
open CancelPickRule (index Selected)
open CancelPickRow (record)
open PackedRule (offset)
open Governance (field)
variable {s t : SvmState} {p id revision total : Ptr} {page : Raw} {expired : Bool}

variable (h : Posted s t p page id revision total expired)
include h

theorem prefixRead (i n : Nat) (fit : i+n ≤ 201) :
    read (after page id revision expired).data (offset (index id)+i) n =
      read page.data (offset (index id)+i) n := by
  have first : 201 ≤ IndividualRead.terms (record page id) := Nat.le_add_right ..
  rw [← CancelPickRow.slice _ _ (by omega),h.layout.target,CancelFields.keep _ _ h.changed.head
    (by omega),CancelPickRow.slice _ _ (by omega)]

theorem format (ok : Selected page id) : PackedRule.codec (after page id revision expired) (index id) := by
  have first : 201 ≤ IndividualRead.terms (record page id) := Nat.le_add_right ..
  have tag := congrArg (List.take 8) h.changed.head
  rw [← h.layout.target,List.take_take,List.take_take,Nat.min_eq_left (by omega)] at tag
  simp only [record,PlacementSiblingRow.bytes,MakerInitRule.part,List.take_take,
    Nat.min_eq_left (by decide : 8 ≤ 390)] at tag
  unfold PackedRule.codec
  dsimp only [field,byte,PackedRule.candidates]
  rw [tag,prefixRead h 152 1 (by decide),prefixRead h 153 1 (by decide),
    prefixRead h 154 1 (by decide),prefixRead h 155 1 (by decide),prefixRead h 197 4 (by decide)]
  exact ok.format

theorem identity (ok : Selected page id) :
    PackedRule.belongs (after page id revision expired) (index id) := by
  unfold PackedRule.belongs
  dsimp only [byte,key,PackedRule.orderId,word]
  rw [prefixRead h 10 32 (by decide),prefixRead h 50 32 (by decide),prefixRead h 8 1 (by decide),
    prefixRead h 9 1 (by decide),prefixRead h 42 8 (by decide),
    CancelFields.keep _ _ h.layout.header (i:=10) (n:=32) (by decide),
    CancelFields.keep _ _ h.layout.header (i:=42) (n:=32) (by decide),
    CancelFields.keep _ _ h.layout.header (i:=9) (n:=1) (by decide),
    CancelFields.keep _ _ h.layout.header (i:=106) (n:=1) (by decide)]
  exact ok.identity

theorem selected (ok : Selected page id) : Selected (after page id revision expired) id := by
  have room := IndividualRead.room (CancelPickRow.format ok)
  have eq : IndividualRead.terms (record (after page id revision expired) id) =
      IndividualRead.terms (record page id) := by rw [h.layout.target,h.changed.offset]
  refine ⟨?_,format h ok,identity h ok,?_,?_⟩
  · rw [CancelPickRule.InPage,byte,CancelFields.keep _ _ h.layout.header (by decide)]
    exact ok.location
  · have flag : PackedChoice.status (after page id revision expired) (index id) =
        if expired then 4 else 3 := by
      rw [PackedChoice.status,← CancelPickRow.start,Nat.add_assoc,← CancelPickRow.byteAt _
        (by rw [eq];omega),h.layout.target,h.changed.status]
    rw [PackedChoice.Current,flag,CancelPagePostRead.cleared h]
    cases expired <;> decide
  · rw [PackedRule.orderId,word,prefixRead h 42 8 (by decide)]
    exact ok.same

/-- A second lookup can still find the same signed ID. The subsequent
active-order check refuses the terminal record with no state change. -/
theorem repeatLookup (ok : Selected page id) :
    CancelPick.select p id t = .ok (CancelPagePostStore.tail p page id) t ∧
    CancelFunds.active (CancelPagePostStore.tail p page id) t = .err 6025 t := by
  refine ⟨(CancelPickResult.complete h.image h.layout.length).mpr ⟨selected h ok,?_,rfl⟩,h.terminal⟩
  rw [h.layout.target,h.changed.offset]
  rfl

end Program.CancelPagePostRepeat
