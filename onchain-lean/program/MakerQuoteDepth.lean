import MakerQuoteRoom

namespace Program.MakerQuoteDepth
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base)
open MakerQuoteLot (count)
open MakerQuoteRoom (limit)
open MakerShape (Valid depth)
open MakerRegionInput (ptr)
variable {x : Bytes} {o : Order} {s : SvmState} {p side : Ptr}

def size (s : SvmState) (p side : Ptr) :=
  if side == 0 then s.readU8 (ptr p 234) else s.readU8 (ptr p 233)

def balance (s : SvmState) (p side : Ptr) :=
  if side == 0 then s.readU64 (ptr p 225) else s.readU64 (ptr p 217)

def endAt (s : SvmState) (p side : Ptr) (o : Order) :=
  s.readU64 (ptr p (base o) + ((size s p side).toUInt64-1)*24)

variable (im : BytesAt s p x) (h : Valid x 190) (which : side.toNat = o.side)

include im h in
theorem mode : (s.readU8 (ptr p 190)).toNat = Wire.read x 190 1 :=
  MakerShapeRead.byteAt im 190 (by have := h.1;omega)

include h in
theorem ladder (o : Order) : MakerShape.Ladder x (base o) (count x o) := by
  obtain ⟨_,_,_,_,_,_,_,_,_,bid,ask⟩ := h
  unfold base count
  split
  · exact ask
  · exact bid

include im h which in
theorem fields :
    (size s p side).toNat = count x o ∧ (balance s p side).toNat = limit x o := by
  have fit : 619 ≤ x.length := h.1
  have equiv : (side == 0) = true ↔ o.side = 0 := by
    rw [beq_iff_eq,← UInt64.toNat_inj,which];rfl
  simp only [size,balance,limit,count,equiv]
  split
  · exact ⟨MakerShapeRead.byteAt im 234 (by omega),read64 im 225 (by omega)⟩
  · exact ⟨MakerShapeRead.byteAt im 233 (by omega),read64 im 217 (by omega)⟩

include im h which in
theorem read (pos : 0 < count x o) :
    (endAt s p side o).toNat = depth x (base o) (count x o) := by
  have sizeEq : (size s p side).toUInt64.toNat = count x o := by
    rw [UInt8.toNat_toUInt64,(fields im h which).1]
  have dec : (size s p side).toUInt64-1 = UInt64.ofNat (count x o-1) := by
    have le : (1:Ptr) ≤ (size s p side).toUInt64 :=
      UInt64.le_iff_toNat_le.mpr (by rw [sizeEq];exact pos)
    rw [← sizeEq,← (show (1:Ptr).toNat = 1 by rfl),← UInt64.toNat_sub_of_le _ _ le,
      UInt64.ofNat_toNat]
  have len : 619 ≤ x.length := h.1
  have cap := (ladder h o).1
  have span : base o+24*(count x o-1)+8 ≤ x.length := by
    unfold base
    split <;> omega
  rw [endAt,dec,depth,ite_eq_right (by omega)]
  rw [show ptr p (base o) + UInt64.ofNat (count x o-1)*24 = ptr p (base o+24*(count x o-1)) from
    MakerRegionInput.step]
  exact read64 im _ span

end Program.MakerQuoteDepth
