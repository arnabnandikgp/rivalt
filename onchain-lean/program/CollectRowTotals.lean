import CollectUpdate
import FundEvent

namespace Program.CollectRowTotals
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio CollectScratch
open CashWire OwnerImage CollectSerialized

/-! A successful row settlement preserves the inputs to the three
additions, including the earlier totals and the signed basis. -/
variable {s t : SvmState} {p a ctx r : Ptr} {i : Nat} {m risk : Raw} {z : Sums}

structure Start (s : SvmState) (p a ctx r : Ptr) (m risk : Raw) (z : Sums) : Prop where
  im : Images s p a r m risk
  room : 112 ≤ s.stackSp.toNat
  sep : s.stackSp.toNat ≤ ctx.toNat
  high : ctx.toNat+128 ≤ r.toNat
  old : StoredSums s ctx z

theorem area (h : Start s p a ctx r m risk z) (cap : i < 16) :
    Area ctx (slot p i) r a := by
  obtain ⟨im,_,_,hi,_⟩ := h
  obtain ⟨margin,ml,snap,rl,_,_,next,above⟩ := im
  have ms := margin.1
  have rs := snap.1
  have addr : (slot p i).toNat = p.toNat + (154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  exact ⟨hi,by omega,above,by omega,by omega⟩

theorem prior (h : Start s p a ctx r m risk z)
    (out : CollectRow.Result s t r (CollectRates.row m risk i)) : StoredSums t ctx z := by
  have lo := h.sep
  have hi := h.high
  have endPos := h.im.marginAbove
  have lim := p.toNat_lt
  have same (j : Ptr) (left : 80 ≤ j.toNat) (right : j.toNat ≤ 112) :
      value t (ctx+j) = value s (ctx+j) := by
    have off : (ctx+j).toNat = ctx.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact unchanged (by unfold Fits;omega)
      (fun k k1 k2 => out.keep k (by omega) (by unfold inSpanNat;omega))
  exact ⟨(same 80 (by decide) (by decide)).trans h.old.owed,
    (same 96 (by decide) (by decide)).trans h.old.risk,
    (same 112 (by decide) (by decide)).trans h.old.losses⟩

theorem priceWord (im : BytesAt s a risk.data) (len : risk.data.length = 243)
    (v : Portfolio.valid (CollectRates.row m risk i) = true) :
    (s.readU64 (a+135)).toNat = price (CollectRates.row m risk i) := by
  have valid := (CollectRates.valid m risk i).mpr (pieces v).2.1
  have eq : RiskWire.signed risk.data 135 16 = ActivateProof.pair (s.readU64 (a+135))
      (s.readU64 (a+143)) := ActivateBounds.signed im 135 (by omega)
  have bound := valid.2.1
  have pos := valid.1
  have hi := ((CollectRates.price _ _).mpr ⟨eq ▸ pos,eq ▸ bound⟩).2.2
  simp only [price,CollectRates.row,eq,hi,ActivateProof.pair,UInt64.toNat_zero,quantum]
  split <;> omega

theorem fields (h : Start s p a ctx r m risk z) (cap : i < 16)
    (v : Portfolio.valid (CollectRates.row m risk i) = true)
    (out : CollectRow.Result s t r (CollectRates.row m risk i)) :
    Fields t (slot p i) r a (CollectRates.row m risk i) := by
  have hi := h.im.riskAbove
  have top := h.im.above
  have after (j : Ptr) (lo : r.toNat+64 ≤ j.toNat) : t.mem j = s.mem j :=
    out.keep j (by omega) (by unfold inSpanNat;omega)
  have snap : BytesAt t a risk.data := FundEvent.move h.im.snapshot
    (fun j lo _ => after j (by omega))
  have leg := CollectLeg.decoded h.im.margin h.im.ml i cap
  have eq : FundSigned.signed (value s (slot p i+12)) = (RiskWire.readLeg m i).basis :=
    congrArg Risk.Leg.basis leg
  have ar := area h cap
  have endPos := ar.slotEnd
  have first := ar.slotAbove
  have addr : (slot p i+12).toNat = (slot p i).toNat+12 :=
    u64_add_ofNat_toNat_noWrap (k := 12) (by omega)
  have rate : (t.readU16 (a+177)).toNat = Wire.read risk.data 177 2 :=
    OwnerRead.read16 snap 177 (by rw [h.im.rl];decide)
  refine ⟨?_,out.trade,out.funding,out.debt,priceWord snap h.im.rl v,?_⟩
  · rw [unchanged (s := s) (by unfold Fits;omega : Fits (slot p i+12))
      (fun j lo _ => after j (by omega))]
    exact CollectPending.packed _ _ eq
  · simp only [CollectRates.row,rate,Int.toNat_natCast]

end Program.CollectRowTotals
