import CollectStores
import CollectBounds

namespace Program.CollectCredits
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectAmounts CollectStores

/-! Source cells are disjoint from the three destination cells. -/
structure Source (r p : Ptr) : Prop where
  fit : Fits p
  apart : Apart (r+16) p ∧ Apart (r+32) p ∧ Apart (r+48) p

structure Values (s : SvmState) (slot r p : Ptr) (x : Row) : Prop where
  signed : Admitted x
  dest : Layout r
  n : Source r p
  f : Source r (p+16)
  tr : Source r (slot+44)
  total : value s p = pack (net x)
  fund : value s (p+16) = pack (pending x)
  trade : FundSigned.signed (value s (slot+44)) = x.leg.trading

def loss (r p : Ptr) : SolanaM Unit := do
  Wide.set (r+16) 0 0
  Wide.set (r+32) 0 0
  Wide.negate (r+48) p

def gain (slot r p : Ptr) : SolanaM Unit := do
  if ← Wide.sign (slot+44) then
    Wide.set (r+16) 0 0
    Wide.copy (r+32) p
  else if ← Wide.sign (p+16) then
    Wide.copy (r+16) p
    Wide.set (r+32) 0 0
  else
    Wide.copy (r+16) (slot+44)
    Wide.copy (r+32) (p+16)

def distribute (slot r p : Ptr) : SolanaM Unit := do
  if ← Wide.sign p then loss r p
  else
    Wide.set (r+48) 0 0
    gain slot r p

variable {s t u : SvmState} {r p slot : Ptr} {x : Row}

theorem neg (s : SvmState) (p : Ptr) (z : Int) (eq : FundSigned.signed (value s p) = z) :
    Wide.sign p s = .ok (decide (z < 0)) s := by
  rw [WideOperation.sign]
  congr 1
  exact Bool.eq_iff_iff.mpr (by rw [decide_eq_true_eq,decide_eq_true_eq,CollectBounds.negative,eq])

theorem empty (s : SvmState) {p : Ptr} (fit : Fits p) :
    WideOperation.Writes s (Wide.set p 0 0) p (pack 0) :=
  WideOperation.set s fit 0 0

theorem debit (h : Values s slot r p x) (negative : net x < 0) :
    ∃ t, loss r p s = .ok () t ∧ Record s t r x := by
  obtain ⟨fa,fb,fc⟩ := h.dest.fits
  obtain ⟨a,b,c⟩ := owing negative
  obtain ⟨v,av,sa⟩ := empty s fa
  obtain ⟨w,bw,sb⟩ := empty v fb
  obtain ⟨z,cz,sc⟩ := WideOperation.negate w fc p
  rw [sb.other h.n.fit h.n.apart.2.1,sa.other h.n.fit h.n.apart.1,h.total,opposite] at sc
  refine ⟨z,(bind_ok_iff ..).mpr ⟨(),_,av,(bind_ok_iff ..).mpr ⟨(),_,bw,cz⟩⟩,?_⟩
  apply debtLast (x := x) (t := v) (u := w) h.dest
  · rw [a];exact sa
  · rw [b];exact sb
  · rw [c];exact sc

theorem retain (h : Values s slot r p x) (debt : Stored s t (r+48) (pack 0)) :
    Values t slot r p x :=
  ⟨h.signed,h.dest,h.n,h.f,h.tr,(debt.other h.n.fit h.n.apart.2.2).trans h.total,
    (debt.other h.f.fit h.f.apart.2.2).trans h.fund,by
      rw [debt.other h.tr.fit h.tr.apart.2.2,h.trade]⟩

theorem credit (h : Values t slot r p x) (debt : Stored s t (r+48) (pack 0))
    (ge : 0 ≤ net x) : ∃ z, gain slot r p t = .ok () z ∧ Record s z r x := by
  obtain ⟨fa,fb,_⟩ := h.dest.fits
  have fund := FundSigned.representable (pending x) (limits h.signed).2.1
  rw [← h.fund] at fund
  have next (v w : SvmState)
      (a : Stored t v (r+16) (pack (settled x).trading))
      (b : Stored v w (r+32) (pack (settled x).funding)) : Record s w r x := by
    have e : due x = 0 := by unfold due;unfold net at ge;omega
    exact debtFirst h.dest (by rw [e];exact debt) a b
  rw [gain,CollectBounds.step (neg t _ _ h.trade)]
  simp only [decide_eq_true_eq]
  split
  · rename_i tr
    obtain ⟨a,b,_⟩ := owesTrade ge tr
    obtain ⟨v,av,sa⟩ := empty t fa
    obtain ⟨z,bz,sb⟩ := WideOperation.copy v fb p
    rw [sa.other h.n.fit h.n.apart.1,h.total] at sb
    refine ⟨z,?_,next v z (by rw [a];exact sa) (by rw [b];exact sb)⟩
    exact (bind_ok_iff ..).mpr ⟨(),_,av,bz⟩
  · rename_i tr
    rw [CollectBounds.step (neg t _ _ fund)]
    simp only [decide_eq_true_eq]
    split
    · rename_i f
      obtain ⟨a,b,_⟩ := owesFunding ge f
      obtain ⟨v,av,sa⟩ := WideOperation.copy t fa p
      obtain ⟨z,bz,sb⟩ := empty v fb
      rw [h.total] at sa
      refine ⟨z,?_,next v z (by rw [a];exact sa) (by rw [b];exact sb)⟩
      exact (bind_ok_iff ..).mpr ⟨(),_,av,bz⟩
    · rename_i f
      obtain ⟨a,b,_⟩ := both (x := x) (by omega) (by omega)
      obtain ⟨v,av,sa⟩ := WideOperation.copy t fa (slot+44)
      obtain ⟨z,bz,sb⟩ := WideOperation.copy v fb (p+16)
      rw [sa.other h.f.fit h.f.apart.1,h.fund] at sb
      have trade := FundSigned.valid _ (WideMemory.size t (slot+44))
      rw [h.trade] at trade
      refine ⟨z,?_,next v z (by rw [a,trade];exact sa) (by rw [b];exact sb)⟩
      exact (bind_ok_iff ..).mpr ⟨(),_,av,bz⟩

theorem run (h : Values s slot r p x) :
    ∃ z, distribute slot r p s = .ok () z ∧ Record s z r x := by
  have signed := FundSigned.representable (net x) (limits h.signed).2.2
  rw [← h.total] at signed
  rw [distribute,CollectBounds.step (neg s _ _ signed)]
  split
  · rename_i lt
    exact debit h (of_decide_eq_true lt)
  · rename_i ge
    obtain ⟨t,op,zero⟩ := empty s h.dest.fits.2.2
    obtain ⟨z,g,out⟩ := credit (retain h zero) zero (by simp only [decide_eq_true_eq] at ge;omega)
    exact ⟨z,(bind_ok_iff ..).mpr ⟨(),_,op,g⟩,out⟩

end Program.CollectCredits
