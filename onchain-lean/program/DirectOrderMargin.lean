import DirectOrderReduction
import PlaceVector

namespace Program.DirectOrderMargin
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlaceShape (bit)
open FillIntentRows (Shape count)
open DirectOrder (unwind trade trim)
variable {s t : SvmState} {p len n tag kind m q session : Ptr} {ix : Bytes}
variable {restricted : Bool} {ma : Raw}

open DirectOrderReduction (Reduces)

def Limited (ma : Raw) (tag : Ptr) (restricted : Bool) :=
  tag = unwind ∨ restricted = true ∨ word ma (PlaceIndex.start (PlaceIndex.count ma)) ≠ 0

def Eligible (ix : Bytes) (ma : Raw) (tag q : Ptr) (restricted : Bool) :=
  byte ma 79 = (if tag = unwind then 1 else 0) ∧ PlaceIndex.count ma ≤ 16 ∧
  (Limited ma tag restricted →
    Reduces q.toBitVec.toInt (bit ix 39 == 1) (Wire.read ix 40 8))

theorem reduce (im : BytesAt s p ix) (shape : Shape ix) :
    (do let side ← loadU8 p 39
        let qty ← loadU64 p 40
        SolanaM.require (trim q (side == 1) qty) 6020) s = .ok () t ↔
      Reduces q.toBitVec.toInt (bit ix 39 == 1) (Wire.read ix 40 8) ∧ t = s := by
  have width := shape.1
  have side : s.readU8 (p+39) = bit ix 39 := PlaceShape.byteAt im 39 (by omega)
  have qty : (s.readU64 (p+40)).toNat = Wire.read ix 40 8 := read64 im 40 (by omega)
  rw [bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),require_ok_iff,
    DirectOrderReduction.checked,side,qty]

theorem complete (im : BytesAt s p ix) (shape : Shape ix)
    (margin : BytesAt s m ma.data) (len : ma.data.length = 1698) :
    trade p m tag q restricted s = .ok () t ↔ Eligible ix ma tag q restricted ∧ t = s := by
  have kind : s.readU8 (m+79) = byte ma 79 := AccountImage.asByte margin 79 (by omega)
  have n := PlaceVector.countAt margin len
  have limit : (tag == unwind || restricted ||
      word ma (PlaceIndex.start (PlaceIndex.count ma)) != 0) = true ↔
      Limited ma tag restricted := by
    simp only [Bool.or_eq_true,bne_iff_ne,beq_iff_eq,or_assoc,Limited]
  rw [trade,bind (RouteRule.byteLoad ..),kind,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,beq_iff_eq,Eligible]
  constructor
  · rintro ⟨_,⟨side,rfl⟩,op⟩
    rw [bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one] at op
    simp only [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,n,
      show (16:Ptr).toNat = 16 by rfl] at op
    obtain ⟨_,⟨cap,rfl⟩,last⟩ := op
    rw [bind (PlaceVector.session margin len _ n cap)] at last
    by_cases h : Limited ma tag restricted
    · rw [ite_eq_left (limit.mpr h),reduce im shape] at last
      exact ⟨⟨side,cap,fun _ => last.1⟩,last.2⟩
    · rw [ite_eq_right (mt limit.mp h),pure_ok_iff] at last
      exact ⟨⟨side,cap,fun yes => False.elim (h yes)⟩,last.2⟩
  · rintro ⟨⟨side,cap,yes⟩,same⟩
    subst t
    refine ⟨s,⟨side,rfl⟩,?_⟩
    rw [bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one]
    simp only [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,n,
      show (16:Ptr).toNat = 16 by rfl]
    refine ⟨s,⟨cap,rfl⟩,?_⟩
    rw [bind (PlaceVector.session margin len _ n cap)]
    by_cases h : Limited ma tag restricted
    · rw [ite_eq_left (limit.mpr h),reduce im shape]
      exact ⟨yes h,rfl⟩
    · rw [ite_eq_right (mt limit.mp h)]
      rfl

end Program.DirectOrderMargin
