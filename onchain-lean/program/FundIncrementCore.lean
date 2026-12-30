import FundFactors

namespace Program.FundIncrementCore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundClip FundScratch FundClipChoice FundFactors

/-! The 48 output bytes occupy the event's increment, signed remainder
and positive denominator fields. Preserve the surrounding event data. -/
def compute (p q src covered cap period price : Ptr) : SolanaM Unit := do
  FundScale.scale p src covered cap
  choose p cap
  multiply p q period price
  Wide.divide q (q+16) p (p+64) (q+32) (← Wide.sign src)

structure Output (s t : SvmState) (p q : Ptr) (r : Quotient) : Prop where
  quo : value t q = WideDivide.pack r.ticks
  rem : value t (q+16) = WideDivide.pack r.remainder
  den : value t (q+32) = r.denominator
  keep : ∀ j : Ptr, p.toNat+80 ≤ j.toNat → ¬ inSpanNat q 48 j → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem divide {p q : Ptr} (l : Layout p q) :
    WideScan.Layout q (q+16) p (p+64) (q+32) :=
  ⟨⟨l.fit 6,l.fit 7,l.fit 0,l.fit 8,l.sep 6 7,l.sep 6 0,l.sep 6 8,l.sep 7 0,l.sep 7 8⟩,
    l.fit 4,l.sep 6 4,l.sep 7 4⟩

theorem run {s : SvmState} {p q src covered cap period price : Ptr} {z : Terms}
    (l : Layout p q) (h : Valid z) (input : FundSigned.signed (value s src) = z.integral)
    (high : p.toNat+80 ≤ src.toNat) (low : src.toNat+16 ≤ q.toNat)
    (c : covered.toNat = z.covered) (a : cap.toNat = z.cfg.cap)
    (time : period.toNat = z.cfg.seconds) (priceEq : price.toNat = z.price) :
    ∃ t, compute p q src covered cap period price s = .ok () t ∧
      Output s t p q (increment z.cfg z.price z.integral z.covered) := by
  obtain ⟨u,one,scaled⟩ := FundScale.run l h input c a
  obtain ⟨v,two,sel⟩ := FundClipChoice.run l scaled a
  obtain ⟨w,three,args⟩ := FundFactors.run l h sel priceEq time
  have sign := args.sign l input high low
  obtain ⟨t,op,fr,quo,rem⟩ := WideDivide.complete (divide l) (args.admitted h) (negative z)
  rw [args.input] at quo rem
  have den := (fr.other (l.fit 8) (l.sep 6 8) (l.sep 7 8)).trans args.den
  refine ⟨t,?_,quo,rem,?_,?_,fr.level.trans args.level,fr.quiet.trans args.quiet⟩
  · exact (bind_ok_iff ..).mpr ⟨(),_,one,(bind_ok_iff ..).mpr ⟨(),_,two,
      (bind_ok_iff ..).mpr ⟨(),_,three,(bind_ok_iff ..).mpr ⟨_,_,sign,op⟩⟩⟩⟩
  · rw [← FundClip.host];exact den
  · intro j hi no
    have a16 : (q+16).toNat = q.toNat+16 := l.pos 7 (by decide)
    have a32 : (q+32).toNat = q.toNat+32 := l.pos 8 (by decide)
    unfold inSpanNat at no
    exact (fr.keep j (by unfold Outside inSpanNat;omega) (by unfold Outside inSpanNat;omega)).trans
      (args.keep j hi (by unfold Outside inSpanNat;omega))

end Program.FundIncrementCore
