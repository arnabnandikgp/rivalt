import CancelPickRule
import IndividualRead
import PlacementSiblingRow

namespace Program.CancelPickRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open PackedRule (offset codec terms orderId belongs)
open PackedChoice (Current)
open OrderRule (Active)
open CancelPick (select row)
variable {s t : SvmState} {p id out : Ptr} {page : Raw}

open CancelPickRule (index small Selected)

/-- The same 390-byte image used by the individual-order reader, here
projected from a packed slot. Account metadata is that of the page. -/
def record (page : Raw) (id : Ptr) : Raw :=
  {page with data := PlacementSiblingRow.bytes page (index id)}

theorem slice (off n : Nat) (fit : off+n ≤ 390) :
    Wire.read (record page id).data off n =
      Wire.read page.data (offset (index id)+off) n :=
  PlacementSiblingRow.slice _ _ _ _ _ fit

theorem byteAt (off : Nat) (fit : off < 390) :
    byte (record page id) off = byte page (offset (index id)+off) :=
  congrArg UInt8.ofNat (slice off 1 fit)

theorem keyAt (off : Nat) (fit : off+32 ≤ 390) :
    key (record page id) off = key page (offset (index id)+off) :=
  congrArg (BitVec.ofNat 256) (slice off 32 fit)

theorem size (len : page.data.length = 6349) (id : Ptr) :
    (record page id).data.length = 390 := by
  have := small id
  simp only [record,PlacementSiblingRow.bytes,MakerInitRule.part,List.length_take,List.length_drop,
    offset,len]
  omega

theorem image (im : BytesAt s p page.data) (len : page.data.length = 6349) (id : Ptr) :
    BytesAt s (row p id) (record page id).data := by
  have := small id
  rw [row,PackedBytes.base]
  exact FundChunk.part im (offset (index id)) 390 (by unfold offset;omega)

theorem count : IndividualRead.count (record page id) = PackedRule.candidates page (index id) :=
  slice 197 4 (by decide)

theorem start : offset (index id) + IndividualRead.terms (record page id) =
    terms page (index id) := by
  rw [IndividualRead.terms,count,terms,Nat.add_assoc]

theorem address (p : Ptr) (page : Raw) (id : Ptr) :
    atOffset (row p id) (IndividualRead.terms (record page id)) =
      atOffset p (terms page (index id)) := by
  rw [row,PackedBytes.base,← start,atOffset,atOffset,atOffset,UInt64.ofNat_add,UInt64.add_assoc]
  rfl

theorem format (ok : Selected page id) : IndividualRead.Codec (record page id) := by
  obtain ⟨tag,a,b,c,d,n⟩ := ok.format
  refine ⟨?_,?_,?_,?_,?_,?_⟩
  · simp only [Governance.field,record,PlacementSiblingRow.bytes,MakerInitRule.part,
      List.drop_zero,List.take_take,Nat.min_eq_left (by decide : 8 ≤ 390)]
    exact tag
  · rw [byteAt _ (by decide)];exact a
  · rw [byteAt _ (by decide)];exact b
  · rw [byteAt _ (by decide)];exact c
  · rw [byteAt _ (by decide)];exact d
  · rw [count];exact n

theorem status (ok : Selected page id) :
    byte (record page id) (IndividualRead.terms (record page id)+56) =
      PackedChoice.status page (index id) := by
  have room := IndividualRead.room (format ok)
  rw [byteAt _ (by omega),← Nat.add_assoc,start]
  rfl

end Program.CancelPickRow
