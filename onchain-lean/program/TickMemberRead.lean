import TickMemberImage
import CollectProgress
import ReleasePayment

namespace Program.TickMemberRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage Portfolio WideMemory
open TickMemberFrame TickMemberWeight TickMemberFunds TickMemberImage
open WideDivide (pack)

/-! Connect both images to the same position. The original claims are
read from the position, the new ones from the prepared collection row. -/
structure Position (s : SvmState) (p ctx : Ptr) (raw : Raw) (x : Row) : Prop where
  bytes : BytesAt s p raw.data
  size : raw.data.length = 157
  leg : x.leg = Venue.Release.leg raw
  valid : Portfolio.valid x = true
  stack : 96 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ ctx.toNat
  below : ctx.toNat+432 ≤ p.toNat

def orders (raw : Raw) := Wire.read raw.data 145 4 != 0

variable {s : SvmState} {p ctx width : Ptr} {raw : Raw} {x : Row}
    (h : Position s p ctx raw x)

include h in
theorem reads :
    TickIndex.lots (s.readU64 (p+57)) = x.leg.q ∧
    (s.readU32 (p+145) != 0) = orders raw ∧
    s.readU64 (p+149) = word raw 149 ∧
    value s (p+65) = pack x.leg.basis := by
  have size := h.size
  have qty := OwnerDelegate.signedRead (OwnerImage.read64 h.bytes 57 (by omega))
  have n : (s.readU32 (p+145)).toNat = Wire.read raw.data 145 4 :=
    OwnerImage.read32 h.bytes 145 (by omega)
  rw [h.leg,Venue.Release.leg]
  refine ⟨?_,?_,OwnerRead.wordAt h.bytes 149 (by omega),?_⟩
  · rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at qty
    rw [show UInt64.ofNat 57 = 57 by rfl] at qty
    change TickIndex.lots _ = RiskWire.signed raw.data 57 8
    unfold TickIndex.lots
    split <;> split at qty <;> omega
  · apply Bool.eq_iff_iff.mpr
    simp only [orders,bne_iff_ne,ne_eq,← UInt32.toNat_inj,UInt32.toNat_zero,n]
  · exact CollectPending.packed s _ (FundSigned.decode h.bytes 65 (by omega))

include h in
theorem original (w : 0 < width.toNat ∧ width.toNat ≤ 1000000000000000) :
    Inputs s (ctx+240) p (p+81) width (word raw 149) x.leg (orders raw) := by
  obtain ⟨qty,num,f,basis⟩ := reads h
  have cap := h.bytes.fits
  have size := h.size
  have low := h.above
  have high := h.below
  have d : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  refine ⟨⟨h.stack,by omega,by omega⟩,by omega,by omega,f,qty,num,?_⟩
  intro _ live
  have pos (i : Nat) (hi : i ≤ 113) :
      (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  have at65 : (p+65).toNat = p.toNat+65 := pos 65 (by decide)
  have at81 : (p+81).toNat = p.toNat+81 := pos 81 (by decide)
  have at97 : (p+81+16).toNat = p.toNat+97 := by rw [UInt64.add_assoc];exact pos 97 (by decide)
  have at113 : (p+81+32).toNat = p.toNat+113 := by rw [UInt64.add_assoc];exact pos 113 (by decide)
  refine ⟨⟨by omega,by omega,by omega,by omega⟩,?_,
    ⟨⟨by omega,CollectContribution.size h.valid⟩,w,(bounds h.valid).1⟩⟩
  have read (i : Nat) (hi : i ≤ 113) : value s (p+UInt64.ofNat i) =
      pack (RiskWire.signed raw.data i 16) :=
    CollectPending.packed s _ (FundSigned.decode h.bytes i (by omega))
  refine ⟨⟨by unfold Fits;omega,by omega,basis⟩,
    ⟨by unfold Fits;omega,by omega,?_⟩,⟨by unfold Fits;omega,by omega,?_⟩,
    ⟨by unfold Fits;omega,by omega,?_⟩⟩
  · rw [h.leg]; exact read 81 (by decide)
  · rw [h.leg,UInt64.add_assoc]; exact read 97 (by decide)
  · rw [h.leg,UInt64.add_assoc]; exact read 113 (by decide)

include h in
theorem updated (w : 0 < width.toNat ∧ width.toNat ≤ 1000000000000000)
    (slot : CollectProgress.SlotData s (ctx+160) x) :
    Inputs s (ctx+328) p (ctx+160) width (word raw 149)
      (ReleasePayment.credit x).position (orders raw) := by
  obtain ⟨qty,num,f,basis⟩ := reads h
  have cap := h.bytes.fits
  have size := h.size
  have low := h.above
  have high := h.below
  have d : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have r : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  have at65 : (p+65).toNat = p.toNat+65 := u64_add_ofNat_toNat_noWrap (k := 65) (by omega)
  have at16 : (ctx+160+16).toNat = (ctx+160).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have at32 : (ctx+160+32).toNat = (ctx+160).toNat+32 :=
    u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  refine ⟨⟨h.stack,by omega,by omega⟩,by omega,by omega,f,qty,num,?_⟩
  intro _ live
  change x.leg.q ≠ 0 at live
  exact ⟨⟨by omega,by omega,by omega,by omega⟩,
    ⟨⟨by unfold Fits;omega,by omega,basis⟩,⟨by unfold Fits;omega,by omega,slot.checkpoint⟩,
      ⟨by unfold Fits;omega,by omega,slot.trade⟩,⟨by unfold Fits;omega,by omega,slot.funding⟩⟩,
    ⟨⟨by change 0 < x.leg.q.natAbs;omega,CollectContribution.size h.valid⟩,w,(bounds h.valid).2⟩⟩

end Program.TickMemberRead
