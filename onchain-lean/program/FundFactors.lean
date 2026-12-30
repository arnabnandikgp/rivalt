import FundClipChoice

namespace Program.FundFactors
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundClip FundScratch FundClipChoice

def multiply (p q period price : Ptr) : SolanaM Unit := do
  Wide.times p p period
  Wide.times (q+32) (p+16) 3600
  Wide.product (p+64) price 1000000

structure Args (s t : SvmState) (p q : Ptr) (z : Terms) : Prop where
  num : value t p = factor z
  price : value t (p+64) = priceTicks z
  den : value t (q+32) = denominator z
  keep : ∀ j : Ptr, p.toNat+80 ≤ j.toNat → Outside (q+32) j → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {s t : SvmState} {p q period price : Ptr} {z : Terms}

theorem run (l : Layout p q) (h : Valid z) (input : Selected s t p z)
    (a : price.toNat = z.price) (time : period.toNat = z.cfg.seconds) :
    ∃ u, multiply p q period price t = .ok () u ∧ Args s u p q z := by
  obtain ⟨_,small,bound,_⟩ := FundClip.fits h
  have num : factor z < 2^128 := by omega
  have den : denominator z < 2^128 := by omega
  obtain ⟨v,op,x⟩ := FundScale.times t (l.fit 0) input.num time num
  have same : value v (p+16) = rateDen z := (x.other (l.fit 1) (l.sep 0 1)).trans input.den
  obtain ⟨w,calcDen,d⟩ := FundScale.times v (l.fit 8) same (show (3600:Ptr).toNat = 3600 by rfl) den
  obtain ⟨u,put,y⟩ := WideOperation.product w (l.fit 4) price 1000000
  refine ⟨u,(bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨(),_,calcDen,put⟩⟩,
    (y.other (l.fit 0) (l.sep 4 0)).trans ((d.other (l.fit 0) (l.sep 8 0)).trans x.eq),
    ?_,(y.other (l.fit 8) (l.sep 4 8)).trans d.eq,?_,
    y.level.trans (d.level.trans (x.level.trans input.tail.level)),
    y.quiet.trans (d.quiet.trans (x.quiet.trans input.tail.quiet))⟩
  · rw [priceTicks,← a];exact y.eq
  · intro j hi apart
    have pos : (cell p q 4).toNat = p.toNat+64 := l.pos 4 (by decide)
    exact (y.keep j (by unfold Outside inSpanNat;omega)).trans ((d.keep j apart).trans
      ((x.keep j (by change Outside p j;unfold Outside inSpanNat;omega)).trans (input.tail.keep j hi)))

theorem Args.admitted (h : Valid z) (args : Args s t p q z) :
    WideDivide.Allowed t p (p+64) (q+32) := by
  rw [WideDivide.Allowed,args.num,args.price,args.den]
  obtain ⟨pos,num,den,price⟩ := FundClip.fits h
  exact ⟨pos,num,den,by omega⟩

theorem Args.input (args : Args s t p q z) :
    WideDivide.Input t p (p+64) (q+32) (negative z) =
      increment z.cfg z.price z.integral z.covered := by
  rw [WideDivide.Input,args.num,args.price,args.den,← FundClip.host];rfl

theorem Args.sign {src : Ptr} (args : Args s t p q z) (l : Layout p q)
    (input : FundSigned.signed (value s src) = z.integral)
    (high : p.toNat+80 ≤ src.toNat) (low : src.toNat+16 ≤ q.toNat) :
    Wide.sign src t = .ok (negative z) t := by
  have pos : (q+32).toNat = q.toNat+32 := l.pos 8 (by decide)
  have room := l.room
  have same : value t src = value s src := by
    apply WideMemory.unchanged (by unfold Fits;omega)
    intro j hj hj'
    exact args.keep j (by omega) (by unfold Outside inSpanNat;omega)
  rw [WideOperation.sign,same,negative,← input]
  have := WideMemory.size s src
  have eq : 2^127 ≤ value s src ↔ FundSigned.signed (value s src) < 0 := by
    unfold FundSigned.signed;split <;> omega
  simp only [eq]

end Program.FundFactors
