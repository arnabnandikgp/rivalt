import CollectAdvance

namespace Program.CollectUpdate
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio CollectScratch CollectAdvance

variable {s : SvmState} {ctx slot r a n : Ptr} {x : Row} {z : Sums}
    {i : Nat} {neg : Prop} [Decidable neg]

theorem run (area : Area ctx slot r a) (f : Fields s slot r a x) (hx : Portfolio.valid x = true)
    (qty : n.toNat = x.leg.q.natAbs) (sign : neg ↔ x.leg.q < 0)
    (room : 32 ≤ s.stackSp.toNat) (sep : s.stackSp.toNat ≤ ctx.toNat)
    (small : i < 16) (b : Bounded z i) (old : StoredSums s ctx z) :
    ∃ y, CollectWalk.accumulate ctx slot r a n neg s = .ok () y ∧ Effect s y ctx (add z x) := by
  have o := offsets area
  have ⟨fd,fm,fl⟩ := o.fits
  have dpos := o.d
  have mpos := o.m
  have lpos := o.l
  obtain ⟨t,one,d⟩ := CollectLimits.debt area f hx small b old
  obtain ⟨risk,loss⟩ := CollectLimits.preserved o d old
  let p := t.stackSp-32
  have depth : p.toNat+32 = s.stackSp.toNat := by
    unfold p
    rw [d.level,UInt64.toNat_sub_of_le s.stackSp 32 (UInt64.le_iff_toNat_le.mpr room),
      show (32:Ptr).toNat = 32 by rfl]
    omega
  have lo := area.riskAbove
  have hi := area.riskEnd
  have row := area.row
  have alloc : stackAlloc 32 t = .ok p {t with stackSp := p} := rfl
  have low := stored d (by omega : (ctx+80).toNat+16 ≤ ctx.toNat+128)
  obtain ⟨px,rate⟩ := prices area f low
  obtain ⟨u,two,tmp⟩ := CollectMargin.run (s := {t with stackSp := p}) (p := p) hx qty px rate
    (by omega) (by omega)
  have keep := CollectLimits.retained o (by omega) tmp.frame
  have risk0 : value u (ctx+96) = z.risk := keep.2.1.trans risk
  obtain ⟨v,three,m⟩ := CollectLimits.margin o hx small b risk0 tmp.weighted
  have src : CollectMark.Sources v p slot r x := by
    apply cells area f (by omega)
    intro j above
    exact (m.keep _ (by unfold Outside inSpanNat;omega)).trans
      ((tmp.frame.keep j (by omega)).trans (low.keep j above))
  have fp : Fits p := by unfold Fits;omega
  have start : value v p = gross x := (m.other fp (.inr (by omega))).trans tmp.valueAt
  obtain ⟨w,four,mark⟩ := CollectMark.run fp hx start sign src
  have unchanged : value w (ctx+112) = z.losses :=
    (mark.other fl (.inl (by omega))).trans ((m.other fl (.inl (by omega))).trans
      (keep.2.2.trans loss))
  obtain ⟨y,five,l⟩ := CollectLoss.run fl hx b small unchanged mark.eq
  refine ⟨y,?_,result (z := add z x) o sep depth d tmp.frame m mark l⟩
  rw [CollectAdvance.split]
  exact (bind_ok_iff ..).mpr ⟨(),_,one,(bind_ok_iff ..).mpr ⟨_,_,alloc,
    (bind_ok_iff ..).mpr ⟨(),_,two,(bind_ok_iff ..).mpr ⟨(),_,three,
      (bind_ok_iff ..).mpr ⟨(),_,four,five⟩⟩⟩⟩⟩

end Program.CollectUpdate
