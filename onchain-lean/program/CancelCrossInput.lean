import CancelCross
import CancelSlotWire
import CancelSequenceWire
import PlacementMarketMove
import PlaceIndex

namespace Program.CancelCrossInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlaceIndex (start count)
open PlacementMarketMove (slot)
variable {s : SvmState} {m r : Ptr} {ma rec : Raw} {i : Nat}

/-- Index selection and market authentication happen in the caller.
This calculation uses just the resulting in-bounds index. -/
structure Input (s : SvmState) (m r : Ptr) (i : Nat) (ma rec : Raw) : Prop where
  margin : BytesAt s m ma.data
  record : BytesAt s r rec.data
  size : ma.data.length = 1698
  width : rec.data.length = 124
  active : i < count ma
  cap : count ma ≤ 16
  apart : m.toNat+1698 ≤ r.toNat

def raw (ma : Raw) (i : Nat) := (ma.data.drop (start i)).take 96
def reserved (ma : Raw) (i : Nat) := Wire.read (raw ma i) 84 8
def orders (ma : Raw) (i : Nat) := Wire.read (raw ma i) 92 4

theorem address (m : Ptr) (i : Nat) : slot m i = m+UInt64.ofNat (start i) := by
  rw [slot,PlacementInsert.ptr,start,UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc]
  rfl

theorem suffix (m : Ptr) (i : Nat) : slot m i+84 = m+UInt64.ofNat (start i+84) := by
  rw [address,UInt64.ofNat_add,UInt64.add_assoc]
  rfl

variable (h : Input s m r i ma rec)
include h

theorem Input.fit : r.toNat+124 ≤ 2^64 := by
  have top := h.record.fits
  rwa [h.width] at top

theorem Input.span : start i+96 ≤ ma.data.length := by
  have := h.active
  have := h.cap
  rw [start,h.size];omega

theorem Input.selected : BytesAt s (slot m i) (raw ma i) := by
  rw [address];exact FundChunk.part h.margin (start i) 96 h.span

theorem Input.len : (raw ma i).length = 96 := by
  have := h.span
  rw [raw,List.length_take,List.length_drop];omega

theorem Input.pos : (slot m i).toNat = m.toNat+154+96*i := by
  have := h.span
  have := h.margin.fits
  rw [address,u64_add_ofNat_toNat_noWrap (by omega),start,Nat.add_assoc]

theorem Input.funds : (s.readU64 (slot m i+84)).toNat = reserved ma i :=
  read64 h.selected 84 (by rw [h.len];decide)

theorem Input.number : (s.readU32 (slot m i+92)).toNat = orders ma i :=
  read32 h.selected 92 (by rw [h.len];decide)

theorem Input.aggregate : s.readU64 (m+91) = word ma 91 :=
  OwnerRead.wordAt h.margin 91 (by rw [h.size];decide)

theorem Input.parent : (s.readU64 (m+101)).toNat = Wire.read ma.data 101 8 :=
  read64 h.margin 101 (by rw [h.size];decide)

theorem Input.execution : (s.readU64 (r+108)).toNat = Wire.read rec.data 108 8 :=
  read64 h.record 108 (by rw [h.width];decide)

end Program.CancelCrossInput
