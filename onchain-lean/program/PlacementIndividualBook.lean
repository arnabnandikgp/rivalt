import PlacementBooked
import PlacementMarketMove
import FirmSuffix

namespace Program.PlacementIndividualBook
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (Room slot)
open CollectSequence (bind)
open RestingSlot (bit)

variable {s t : SvmState} {m r p prev held total : Ptr} {opening done : Bool}
    {i : Nat} {ma rec : Raw} {raw : Bytes}

/-- The mask requirement follows from a successful cross booking on its
own. It does not assume any description of the dynamic account list. -/
theorem complete (ok : PlacementPosting.book m r p prev held total false opening done s = .ok () t) :
    done = true := by
  obtain ⟨⟨⟩,v,_,rest⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨⟨⟩,w,finish,_⟩ := (bind_ok_iff ..).mp rest
  rw [PlaceExit.finish,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),ite_eq_right (by decide : ¬false = true),
    PlaceExit.counters,bind_ok_iff] at finish
  obtain ⟨⟨⟩,_,pass,_⟩ := finish
  exact ((require_ok_iff ..).mp pass).1

/-- Insertion may move the selected slot, change the vector count or
install a fresh slot. Only the first 150 original margin bytes are
required here. The supplied slot image is the one after preparation. -/
structure Input (s : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw) (raw : Bytes) : Prop where
  margin : BytesAt s m (ma.data.take 150)
  record : BytesAt s r rec.data
  selected : BytesAt s (slot m i) raw
  size : ma.data.length = 1698
  width : rec.data.length = 124
  len : raw.length = 96
  small : i < 16
  room : Room m
  apart : m.toNat+1698 ≤ r.toNat
  above : s.stackSp.toNat ≤ m.toNat
  depth : 112 ≤ s.stackSp.toNat

variable (h : Input s m r i ma rec raw)
include h

theorem Input.inputs : PlaceStages.Inputs s m r (ma.data.take 150) rec.data := by
  have := h.apart
  have := h.above
  exact ⟨⟨h.margin,h.above⟩,⟨h.record,by omega⟩,by rw [List.length_take,h.size];decide,
    by rw [h.width];exact Nat.le_refl _,by omega,h.depth⟩

theorem Input.layout : PlacementBooked.Layout m r (slot m i) (ma.data.take 150) rec.data := by
  have := h.apart
  have := h.small
  have := h.room.pos i (by omega)
  have := r.toNat_lt
  exact ⟨by omega,by rw [List.length_take];omega,.inl (by omega)⟩

omit h in
theorem parent (ma : Raw) : Wire.read (ma.data.take 150) 101 8 = Wire.read ma.data 101 8 :=
  FirmSuffix.readEq (n:=150) (by simp [List.take_take]) 101 8 (by decide)

theorem Input.before : (s.readU64 (slot m i+84)).toNat = Wire.read raw 84 8 :=
  read64 h.selected 84 (by rw [h.len];decide)

theorem Input.count : (s.readU32 (slot m i+92)).toNat = Wire.read raw 92 4 :=
  read32 h.selected 92 (by rw [h.len];decide)

theorem Input.aggregate : s.readU64 (m+91) = word ma 91 := by
  have eq : Wire.read (ma.data.take 150) 91 8 = Wire.read ma.data 91 8 :=
    FirmSuffix.readEq (n:=150) (by simp [List.take_take]) 91 8 (by decide)
  rw [word,← eq,← read64 h.margin 91 (by rw [List.length_take,h.size];decide),UInt64.ofNat_toNat]
  rfl

end Program.PlacementIndividualBook
