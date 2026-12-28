import CollectLimits

namespace Program.CollectAdvance
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectContribution CollectPortfolio CollectScratch

/-! Compose the three writes across the scratch products. Neither the
slots, selected risk records nor the other rows are modified here. -/
def update (p ctx slot r a n : Ptr) (neg : Prop) [Decidable neg] : SolanaM Unit := do
  CollectMargin.compute p a n
  Wide.add (ctx+96) (ctx+96) (p+16)
  CollectMark.mark p slot r neg
  CollectLoss.take (ctx+112) p

theorem split (ctx slot r a n : Ptr) (neg : Prop) [Decidable neg] :
    CollectWalk.accumulate ctx slot r a n neg = (do
      Wide.add (ctx+80) (ctx+80) (r+48)
      let p ← stackAlloc 32
      update p ctx slot r a n neg : SolanaM Unit) := by
  by_cases h : neg <;>
    simp only [CollectWalk.accumulate,update,CollectMargin.compute,CollectMark.mark,
      CollectMark.scaled,CollectMark.adjust,CollectLoss.take,h,ite_true,ite_false,
      GovernRole.assoc,CreateInvoke.pureBind]

structure Effect (s t : SvmState) (ctx : Ptr) (z : Sums) : Prop where
  stored : StoredSums t ctx z
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp.toNat+32 = s.stackSp.toNat
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s

variable {s t u v w y : SvmState} {p ctx slot r a n : Ptr} {x : Row} {z : Sums}
    {i : Nat} {neg : Prop} [Decidable neg]

theorem result (o : Offsets ctx) (sep : s.stackSp.toNat ≤ ctx.toNat)
    (depth : p.toNat+32 = s.stackSp.toNat)
    (d : Stored s t (ctx+80) z.owed)
    (tmp : Tail {t with stackSp := p} u (p.toNat+32))
    (m : Stored u v (ctx+96) z.risk)
    (mark : Stored v w p (pack (claim x)))
    (l : Stored w y (ctx+112) z.losses) : Effect s y ctx z := by
  obtain ⟨fd,fm,_⟩ := o.fits
  have same := (CollectLimits.retained o (by omega) tmp).1
  obtain ⟨_,_,_,_⟩ := o
  refine ⟨⟨?_,?_,l.eq⟩,?_,?_,l.quiet.trans (mark.quiet.trans
    (m.quiet.trans (tmp.quiet.trans d.quiet)))⟩
  · rw [l.other fd (.inr (by omega)),mark.other fd (.inl (by omega)),
      m.other fd (.inr (by omega)),same]
    exact d.eq
  · rw [l.other fm (.inr (by omega)),mark.other fm (.inl (by omega)),m.eq]
  · intro j above away
    refine (l.keep _ ?_).trans ((mark.keep _ ?_).trans ((m.keep _ ?_).trans
      ((tmp.keep j (by omega)).trans (d.keep j ?_))))
    all_goals unfold Outside inSpanNat;omega
  · rw [l.level,mark.level,m.level,tmp.level]
    exact depth

end Program.CollectAdvance
