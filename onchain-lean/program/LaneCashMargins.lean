import LaneCashMirror

namespace Program.LaneCashMargins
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

def write (ctx risk q size raw rate : Ptr) : SolanaM Unit := do
  Wide.product q size raw
  Wide.times (ctx+96) q (← loadU16 risk 177).toUInt64
  Wide.times (ctx+80) q rate

structure Result (s t : SvmState) (ctx q : Ptr) (x : Row) (p : Policy) : Prop where
  size : value t q = gross x
  initial : value t (ctx+96) = weight x
  stress : value t (ctx+80) = weighted x p
  keep : ∀ j : Ptr, q.toNat+16 ≤ j.toNat →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+112 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem run (h : Area ctx slot r risk) (ok : valid x)
    (count : size.toNat = x.leg.q.natAbs) (raw : Ptr) (pr : raw.toNat = price x)
    (ri : (s.readU16 (risk+177)).toNat = x.initial.toNat) (rs : rate.toNat = p.stressBps)
    (lim : p.stressBps ≤ 10000) (low : q.toNat+16 ≤ ctx.toNat) :
    ∃ t, write ctx risk q size raw rate s = .ok () t ∧ Result s t ctx q x p := by
  have off := CollectScratch.offsets h
  obtain ⟨g,f,_⟩ := off.fits
  obtain ⟨_,_,_,_,_⟩ := h
  obtain ⟨_,_,_,_⟩ := off
  have a : (risk+177).toNat = risk.toNat+177 := u64_add_ofNat_toNat_noWrap (k:=177) (by omega)
  have fq : Fits q := by unfold Fits;omega
  obtain ⟨u,prod,base⟩ := WideOperation.product s fq size raw
  rw [count,pr] at base
  have keep := FundScratch.stored base (Nat.le_refl _)
  have same : (u.readU16 (risk+177)).toUInt64.toNat = x.initial.toNat := by
    rw [CollectMargin.half keep (by omega) (by omega),UInt16.toNat_toUInt64,ri]
  have read : loadU16 risk 177 u = .ok (u.readU16 (risk+177)) u := rfl
  obtain ⟨v,mul,ordinary⟩ := WideOperation.times u f q (u.readU16 (risk+177)).toUInt64
  obtain ⟨t,endOp,stress⟩ := WideOperation.times v g q rate
  have initial := (LaneCashValuation.bounds ok lim).1
  have extra := (LaneCashValuation.bounds ok lim).2
  unfold weight gross at initial
  unfold weighted gross at extra
  have stable := (ordinary.other fq (.inr (by omega))).trans base.eq
  rw [base.eq,same,Nat.mod_eq_of_lt initial] at ordinary
  rw [stable,rs,Nat.mod_eq_of_lt extra] at stress
  refine ⟨t,?_,(stress.other fq (.inr (by omega))).trans stable,
    (stress.other f (.inl (by omega))).trans ordinary.eq,stress.eq,?_,
    stress.level.trans (ordinary.level.trans base.level),
    stress.quiet.trans (ordinary.quiet.trans base.quiet)⟩
  · rw [write,CollectSequence.bind prod,CollectSequence.bind read,CollectSequence.bind mul,endOp]
  · intro j hi out
    exact (stress.keep j (by unfold WideMemory.Outside inSpanNat;omega)).trans
      ((ordinary.keep j (by unfold WideMemory.Outside inSpanNat;omega)).trans (keep.keep j hi))

end Program.LaneCashMargins
