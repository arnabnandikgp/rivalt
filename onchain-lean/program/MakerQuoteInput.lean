import MakerQuoteReply
import MakerShapeFull

namespace Program.MakerQuoteInput
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order order base)
open MakerQuoteLot (origin)
open MakerQuoteReady (Admitted start)
open MakerRegionInput (ptr)
open MakerQuoteWord (word)
variable {s : SvmState} {p a ix side lots inv used anchor : Ptr} {b r : Raw} {msg : Bytes}
  {o : Order}

structure Input (s : SvmState) (p a ix : Ptr) (b r : Raw) (msg : Bytes) : Prop where
  book : BytesAt s p b.data
  price : BytesAt s a r.data
  args : FundBuffer.Source s ix msg
  size : 619 ≤ b.data.length
  priceSize : 82 ≤ r.data.length
  width : 142 ≤ msg.length
  room : 168 < s.stackSp.toNat

structure Values (o : Order) (side lots inv used anchor : Ptr) : Prop where
  sideEq : side.toNat = o.side
  lotsEq : lots.toNat = o.lots
  invEq : inv.toBitVec.toInt = o.inventory
  usedEq : used.toNat = o.consumed
  anchorEq : anchor.toNat = o.anchor

variable (h : Input s p a ix b r msg) (v : Values o side lots inv used anchor)

include h in
theorem values : Values (order msg r) (s.readU8 (ix+117)).toUInt64
    (s.readU64 (ix+118)) (s.readU64 (ix+126)) (s.readU64 (ix+134)) (s.readU64 (a+58)) := by
  have size := h.width
  have price := h.priceSize
  have data := h.args.image
  exact ⟨by rw [UInt8.toNat_toUInt64];exact MakerShapeRead.byteAt data 117 (by omega),
    read64 data 118 (by omega),OwnerDelegate.signedRead (read64 data 126 (by omega)),
    read64 data 134 size,read64 h.price 58 (by omega)⟩

include v in
theorem grid (p : Ptr) :
    (if side == 0 then ptr p 190+237 else ptr p 190+45) = ptr p (base o) := by
  have equiv : (side == 0) = true ↔ o.side = 0 := by
    rw [beq_iff_eq,← UInt64.toNat_inj,v.sideEq];rfl
  simp only [base,equiv]
  split
  · exact MakerShapeRead.shift p 190 237
  · exact MakerShapeRead.shift p 190 45

include h v in
theorem distance (ready : Admitted b.data o) :
    (if side == 0 then 200000000 + s.readU64 (ptr p 190+3) - inv
      else 200000000 + inv - s.readU64 (ptr p 190+3)) = UInt64.ofNat (start b.data o) := by
  have equiv : (side == 0) = true ↔ o.side = 0 := by
    rw [beq_iff_eq,← UInt64.toNat_inj,v.sideEq];rfl
  have len := h.size
  have t : (s.readU64 (ptr p 190+3)).toBitVec.toInt = RiskWire.signed b.data 193 8 := by
    rw [show ptr p 190+3 = ptr p 193 from MakerShapeRead.shift p 190 3]
    exact OwnerDelegate.signedRead (read64 h.book 193 (by omega))
  have bound := (MakerQuoteReady.distance ready (Nat.zero_le o.lots)).2.2.2
  simp only [Nat.add_zero,Int.natCast_zero,Int.add_zero,origin] at bound
  rw [← MakerQuoteWord.signed (s.readU64 (ptr p 190+3)),← MakerQuoteWord.signed inv,t,v.invEq]
  simp only [equiv,show (200000000:Ptr) = word 200000000 by rfl,
    MakerQuoteWord.add,MakerQuoteWord.sub,MakerQuoteWord.nat]
  split at bound <;> rename_i dir <;> simp [dir] <;> congr 1 <;> omega

end Program.MakerQuoteInput
