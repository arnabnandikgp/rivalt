import CancelCrossFrame

namespace Program.CancelCrossWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CancelCrossInput (Input raw reserved orders)
open PlacementMarketMove (slot)
open CancelCrossStage (stage room)
open CancelCrossResult (result after)
open PlaceIndex (start)
variable {s t : SvmState} {m r held total : Ptr} {ma rec : Raw} {i : Nat} {done : Bool}

def slotImage (ma : Raw) (i : Nat) (held : Ptr) :=
  Wire.put ma.data (start i+84) (CancelSlotWire.suffix (raw ma i) held)

def stagedBytes (ma : Raw) (i : Nat) (held total : Ptr) :=
  write64 (slotImage ma i held) 91 total

def marginImage (ma : Raw) (i : Nat) (held total : Ptr) :=
  CancelSequenceWire.raised (stagedBytes ma i held total) 101

variable (h : Input s m r i ma rec)
include h

theorem slotWidth (held : Ptr) : (slotImage ma i held).length = 1698 := by
  exact (overwrite ma.data (CancelSlotWire.suffix (raw ma i) held) (start i+84)
    (by rw [CancelSlotWire.widthOf];exact h.span)).1.trans h.size

theorem stagedWidth (held total : Ptr) : (stagedBytes ma i held total).length = 1698 := by
  exact (length64 (slotImage ma i held) 91 total (by rw [slotWidth h];decide)).trans (slotWidth h held)

theorem slotOut (ok : CancelSlot.change (slot m i) held s = .ok () t) :
    StoreImage.Updated s t m (slotImage ma i held) := by
  have hi := room h
  have fit := h.fit
  have off : (slot m i+84).toNat = (slot m i).toNat+84 :=
    u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have out := CancelSlotResult.stored (by omega) ok
  have amount := out.released
  have n := out.count
  rw [h.funds,CancelCrossInput.reserved] at amount
  rw [h.number,CancelCrossInput.orders] at n
  refine StoreImage.put h.margin (start i+84) (CancelSlotWire.suffix (raw ma i) held)
    (by rw [CancelSlotWire.widthOf];exact h.span)
    (by rw [CancelSlotWire.widthOf];decide) ?_ ?_ out.trace
  · rw [← CancelCrossInput.suffix]
    refine Output.join (width ..) (Output.word64 ?_) ?_
    · change (t.readU64 (slot m i+84)).toNat = _
      omega
    · rw [UInt64.add_assoc]
      exact Output.word32 (show (t.readU32 (slot m i+92)).toNat =
        Wire.read (raw ma i) 92 4-1 by omega)
  · intro z no
    rw [← CancelCrossInput.suffix,CancelSlotWire.widthOf] at no
    exact out.keep z (by unfold inSpanNat at no;omega)

theorem provisional (yes : held.toNat ≤ reserved ma i ∧ 0 < orders ma i) (total : Ptr) :
    StoreImage.Updated s (stage s m i held total) m (stagedBytes ma i held total) ∧
    BytesAt (stage s m i held total) r rec.data := by
  have op : CancelSlot.change (slot m i) held s = .ok () (CancelSlotResult.written s (slot m i) held) :=
    (CancelSlotWire.result h.selected h.len).mpr ⟨yes,rfl⟩
  have initial := slotOut h op
  have final : StoreImage.Updated s (stage s m i held total) m (stagedBytes ma i held total) :=
    StoreImage.compose initial (StoreImage.word initial.data 91 total (by rw [slotWidth h];decide))
      ((slotWidth h held).trans (stagedWidth h held total).symm)
  exact ⟨final,CreateStore.preserved final h.record (.inl (by rw [stagedWidth h];exact h.apart))⟩

theorem receipt (ok : CancelCross.commit m r (slot m i) held total done s = .ok () t) :
    CancelCrossFrame.Effect s t m r i ma rec held total ∧
    BytesAt t m (marginImage ma i held total) ∧
    BytesAt t r (CancelSequenceWire.raised rec.data 108) := by
  have out := CancelCrossFrame.stored h ok
  have yes := ((result h).mp ok).1.1
  obtain ⟨updated,record⟩ := provisional h yes total
  rw [after h yes] at ok
  exact ⟨out,(CancelSequenceWire.receipt updated.data record (by rw [stagedWidth h];decide)
    h.width (by rw [stagedWidth h];exact h.apart) ok).2⟩

end Program.CancelCrossWire
