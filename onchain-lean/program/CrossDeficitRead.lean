import CrossDeficitPrepare
import CancelKeeperReads

namespace Program.CrossDeficitRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open WideMemory (Fits Apart value Stored)
open WideDivide (pack)
open WideOperation (Writes)
open CollectSequence (bind)
open CollectPending (packed)
variable {s t u : SvmState} {p a r n price : Ptr} {short : Bool}
open CrossDeficitMark (Terms scaled fit same gross)
open AdlPermitNet (Frame saved)

open CrossDeficitEligibility (Current)
open CrossDeficitPrepare (net)
variable {i : Nat} {ma : Ptr}

theorem decoded {s : SvmState} {p : Ptr} {m : CashWire.Raw}
    (im : BytesAt s p m.data) (i : Nat) (room : 154+96*i+76 ≤ m.data.length) :
    CollectLeg.leg s (p+UInt64.ofNat (154+96*i)) = RiskWire.readLeg m i := by
  let off := 154 + 96*i
  have q := OwnerDelegate.signedRead (read64 im (off+4) (by unfold off;omega))
  have g (j : Nat) (sz : j ≤ 60) := FundSigned.decode im (off+j) (by unfold off;omega)
  have b := g 12 (by decide)
  have c := g 28 (by decide)
  have t := g 44 (by decide)
  have f := g 60 (by decide)
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at q b c t f
  rw [RiskWire.readLeg,CollectLeg.leg,← q,← b,← c,← t,← f]
  rfl


abbrev pos (ma : Ptr) (i : Nat) := ma+UInt64.ofNat (154+96*i)

theorem atIndex (ma : Ptr) (n : Ptr) :
    PlacementInsert.ptr ma n = pos ma n.toNat := by
  rw [PlacementInsert.ptr,pos,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat,
    ← UInt64.add_assoc]
  rfl

structure Images (s : SvmState) (p ma r : Ptr) (b : Bundle) (x : Item) (i : Nat) : Prop where
  margin : BytesAt s ma b.ma.raw.data
  risk : BytesAt s r x.risk.raw.data
  room : 154+96*i+96 ≤ b.ma.raw.data.length
  low : p.toNat+96 ≤ ma.toNat
  high : p.toNat+96 ≤ r.toNat

theorem priceValue (lo hi : Ptr) (zero : hi = 0) :
    lo.toNat = (ActivateProof.pair lo hi * Portfolio.quantum).toNat / 1000000 := by
  simp only [zero,ActivateProof.pair,UInt64.toNat_zero,Portfolio.quantum]
  split <;> omega

theorem reads (h : Images s p ma r b x i) (valid : Current rt slot b rest i x) :
    CancelKeeperReads.Data s p (pos ma i) r x.leg := by
  obtain ⟨key,sk,rk,_,_,_,_,_,quote⟩ := valid.addresses
  have width := quote.2.1.2.2.1
  have top := h.margin.fits
  have := h.low
  have := h.high
  have := h.room
  have := h.risk.fits
  have addr : (pos ma i).toNat = ma.toNat + (154+96*i) :=
    u64_add_ofNat_toNat_noWrap (k:=154+96*i) (by omega)
  have sound := valid.valid
  rw [valid.input] at sound ⊢
  have bounds := (CollectRates.valid _ _ _).mpr (PlacementPreview.soundIff.mp sound).2
  apply CancelKeeperReads.fromRow _ h.risk width
  refine ⟨⟨by omega,by omega,by omega,by omega⟩,⟨decoded h.margin i (by omega),
    FundSigned.decode h.risk 181 (by omega)⟩,?_,?_⟩
  · have eq : RiskWire.signed x.risk.raw.data 135 16 = ActivateProof.pair (s.readU64 (r+135))
        (s.readU64 (r+143)) := ActivateBounds.signed h.risk 135 (by omega)
    have zero := ((CollectRates.price _ _).mpr ⟨eq ▸ bounds.1,eq ▸ bounds.2.1⟩).2.2
    simp only [CollectContribution.price,CollectRates.row,eq]
    exact priceValue _ _ zero
  · have init : (s.readU16 (r+177)).toNat = Wire.read x.risk.raw.data 177 2 :=
      OwnerRead.read16 h.risk 177 (by omega)
    simp only [CollectRates.row,init,Int.toNat_natCast]

abbrev qty (s : SvmState) (a : Ptr) := s.readU64 (a+4)
abbrev magnitude (s : SvmState) (a : Ptr) := PlacementPortfolio.size (qty s a)
abbrev negative (s : SvmState) (a : Ptr) := decide (qty s a ≥ 0x8000000000000000)

theorem terms (data : CancelKeeperReads.Data s p a r x.leg)
    (ok : PlacementPreview.sound x.leg = true) :
    Terms s p a r (magnitude s a) (s.readU64 (r+135)) (negative s a) x := by
  have fields := data.view.input
  obtain ⟨_,_,_,_⟩ := fields.area
  exact ⟨by omega,by omega,by omega,by omega,fields.fields,fields.scaled ok,
    fields.size,fields.sign,ok⟩

theorem debt (h : Images s p ma r b x i) (valid : Current rt slot b rest i x) :
    let a := pos ma i
    ∃ t, Frame s t p ∧
      (if CrossDeficitPending.valid x then
        CrossDeficitHold.prepare p a r (magnitude s a) (s.readU64 (r+135)) (negative s a) s = .ok () t ∧
          value t p = pack (net x) ∧ Wide.sign p t = .ok (decide (0 < CrossDeficitRule.debt x)) t
       else CrossDeficitHold.prepare p a r (magnitude s a) (s.readU64 (r+135)) (negative s a) s =
          .err 6010 t) := by
  obtain ⟨u,frame,out⟩ := CrossDeficitPrepare.result (terms (reads h valid) valid.valid)
  refine ⟨u,frame,?_⟩
  by_cases good : CrossDeficitPending.valid x
  · rw [ite_eq_left good] at out ⊢
    exact ⟨out.1,out.2,CrossDeficitPrepare.owing valid.valid out.2⟩
  · rw [ite_eq_right good] at out ⊢
    exact out

end Program.CrossDeficitRead
