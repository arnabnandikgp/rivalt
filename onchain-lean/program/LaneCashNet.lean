import LaneCashMargins

namespace Program.LaneCashNet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideDivide (pack)
open WideMemory (value Fits Apart Stored)
open Portfolio (Row valid settled due)
open CollectContribution (gross price weight products)
open CollectScratch (Area Fields Offsets)
open FundScratch (Tail)
open LaneCashHealth (Policy)
variable {s t u v y z : SvmState} {ctx ip risk size rate q slot r : Ptr}
  {x : Row} {p : Policy} {neg : Bool}
open LaneCashValuation (Layout weighted)

def calculate (ctx risk q size raw rate slot r : Ptr) (neg : Bool) : SolanaM Unit := do
  LaneCashMargins.write ctx risk q size raw rate
  CollectMark.mark q slot r (neg = true)
  LaneCashValuation.loss (ctx+112) q

structure Result (s t : SvmState) (ctx q : Ptr) (x : Row) (p : Policy) : Prop where
  initial : value t (ctx+96) = weight x
  stress : value t (ctx+80) = weighted x p
  loss : value t (ctx+112) = LaneCashHealth.unpaid x
  keep : ∀ j : Ptr, q.toNat+16 ≤ j.toNat →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem run (h : Area ctx slot r risk) (ok : valid x)
    (count : size.toNat = x.leg.q.natAbs) (raw : Ptr) (pr : raw.toNat = price x)
    (f : Fields s slot r risk x) (sign : neg = true ↔ x.leg.q < 0)
    (rs : rate.toNat = p.stressBps) (lim : p.stressBps ≤ 10000)
    (low : q.toNat+16 ≤ ctx.toNat) (old : value s (ctx+112) = 0) :
    ∃ t, calculate ctx risk q size raw rate slot r neg s = .ok () t ∧ Result s t ctx q x p := by
  obtain ⟨u,first,m⟩ := LaneCashMargins.run h ok count raw pr f.rate rs lim low
  have data := CollectScratch.cells h f low (t:=u) (fun j hi => m.keep j (by omega) (.inr (by omega)))
  have o := CollectScratch.offsets h
  obtain ⟨g,i,l⟩ := o.fits
  obtain ⟨_,_,_,_⟩ := o
  have fq : Fits q := by unfold Fits;omega
  obtain ⟨v,second,net⟩ := CollectMark.run fq ok m.size sign data
  have zero : value v (ctx+112) = 0 := by
    rw [net.other l (.inl (by omega)),
      WideMemory.unchanged (s:=s) l (fun j _ _ => m.keep j (by omega) (.inr (by omega))),old]
  obtain ⟨t,last,loss⟩ := LaneCashValuation.check ok l zero net.eq
  refine ⟨t,?_,?_,?_,loss.eq,?_,loss.level.trans (net.level.trans m.level),
    loss.quiet.trans (net.quiet.trans m.quiet)⟩
  · rw [calculate,CollectSequence.bind first,CollectSequence.bind second,last]
  · rw [loss.other i (.inr (by omega)),net.other i (.inl (by omega)),m.initial]
  · rw [loss.other g (.inr (by omega)),net.other g (.inl (by omega)),m.stress]
  · intro j hi out
    exact (loss.keep j (by unfold WideMemory.Outside inSpanNat;omega)).trans
      ((net.keep j (by unfold WideMemory.Outside inSpanNat;omega)).trans (m.keep j hi (by omega)))

end Program.LaneCashNet
