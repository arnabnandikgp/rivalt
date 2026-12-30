import FundScratch

namespace Program.FundRate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec FundScratch

def compute (p q : Ptr) : SolanaM Unit := do
  let negative ← Wide.less (p+32) (q+32)
  FundDeviation.choose (p+64) (q+32) (p+16) (p+32) negative
  Wide.scale (p+80)
  Wide.divide q (q+16) (p+64) (p+80) (q+32) negative

structure Output (s t : SvmState) (q : Ptr) (r : Quotient) : Prop where
  quo : value t q = WideDivide.pack r.ticks
  rem : value t (q+16) = WideDivide.pack r.remainder
  den : value t (q+32) = r.denominator
  tail : Tail s t (q.toNat+48)

variable {s t u : SvmState} {q p : Ptr} {x : Depth} {r : Quotient}

theorem Output.start (post : Output t u q r) (pre : Tail s t (q.toNat+48)) :
    Output s u q r := ⟨post.quo,post.rem,post.den,pre.thenTail post.tail⟩

theorem scale (s : SvmState) (fit : Fits p) :
    WideOperation.Writes s (Wide.scale p) p (10^21) := WideOperation.set s fit 0x35c9adc5dea00000 0x36

theorem run (h : Layout p q) (ok : Valid x)
    (hm : value s (q+32) = mid x) (hb : value s (p+16) = bid x) (ha : value s (p+32) = ask x) :
    ∃ t, compute p q s = .ok () t ∧ Output s t q (result x) := by
  have neg : Wide.less (p+32) (q+32) s = .ok (negative x) s := by
    rw [WideOperation.less,ha,hm];rfl
  obtain ⟨u,op,d⟩ := FundDeviation.chosen s (h.fit 4) hm hb ha
  obtain ⟨v,mul,k⟩ := scale u (h.fit 5)
  have den : value v (q+32) = mid x :=
    (k.other (h.fit 8) (h.sep 5 8)).trans ((d.other (h.fit 8) (h.sep 4 8)).trans hm)
  have factor : value v (p+64) = distance x := (k.other (h.fit 4) (h.sep 5 4)).trans d.eq
  obtain ⟨pos,small,bound⟩ := FundDepth.fits ok
  have adm : WideDivide.Allowed v (p+64) (p+80) (q+32) := by
    have b : value v (p+80) = 10^21 := k.eq
    rw [WideDivide.Allowed,den,factor,b]
    exact ⟨pos,small,bound,by decide⟩
  have eq : WideDivide.Input v (p+64) (p+80) (q+32) (negative x) = result x := by
    have b : value v (p+80) = 10^21 := k.eq
    rw [WideDivide.Input,den,factor,b];rfl
  obtain ⟨t,last,f,quo,rem⟩ := WideDivide.complete h.divide adm (negative x)
  rw [eq] at quo rem
  have frame : Tail v t (q.toNat+48) := by
    refine ⟨?_,f.level,f.quiet⟩
    intro y above
    have qr : (q+16).toNat+16 ≤ q.toNat+48 := h.below 7
    exact f.keep y (by unfold Outside inSpanNat;omega) (by unfold Outside inSpanNat;omega)
  have eqDen : value t (q+32) = mid x :=
    (f.other (h.fit 8) (h.sep 6 8) (h.sep 7 8)).trans den
  refine ⟨t,?_,quo,rem,?_,(stored d (h.below 4)).thenTail ((stored k (h.below 5)).thenTail frame)⟩
  · exact (bind_ok_iff ..).mpr ⟨_,_,neg,(bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨(),_,mul,last⟩⟩⟩
  · exact eqDen

end Program.FundRate
