import TickPatch

namespace Program.TickAdjust
open LeanSVM LeanSVM.Verify Venue WideMemory TickCell TickDelta
open WideDivide (pack)
open TickMemberActive (Fields)

/-! The aggregate arithmetic is identical for entry and exit except
for the sign. Keep input and output at the same three wide addresses. -/
def change (add : Bool) (p m : Ptr) :=
  if add then Wide.add p p m else Wide.sub p p m

def applyChange (add : Bool) (p m : Ptr) : SolanaM Unit := do
  change add (p+12) (m+27)
  change add (p+28) (m+43)
  change add (p+44) (m+59)

def delta (add : Bool) (x y : Int) := if add then x+y else x-y

structure Words (s : SvmState) (p : Ptr) (c : Venue.Tick.Cell) : Prop where
  qty : value s (p+12) = pack c.q
  wt : value s (p+28) = pack c.weight
  funds : value s (p+44) = pack c.cash

structure Frame (s t : SvmState) (p : Ptr) : Prop where
  keep : ∀ j : Ptr, j.toNat < p.toNat+12 ∨ p.toNat+60 ≤ j.toNat → t.mem j = s.mem j
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s
  level : t.stackSp = s.stackSp

variable {s t : SvmState} {p m : Ptr} {x y : Int} {c : Venue.Tick.Cell} {z : Venue.Tick.Member}

theorem read (s : SvmState) (p w : Ptr) : Words s p (cell s p w) := by
  refine ⟨(FundSigned.valid _ (size ..)).symm,(FundSigned.valid _ (size ..)).symm,?_⟩
  have bound := size s (p+44)
  simp only [cell,pack]
  omega

theorem part (add : Bool) (fit : Fits p) (a : value s p = pack x) (b : value s m = pack y) :
    WideOperation.Writes s (change add p m) p (pack (delta add x y)) := by
  cases add
  · have op := WideOperation.sub s fit p m
    rw [a,b,CollectAmounts.difference] at op
    exact op
  · have op := WideOperation.add s fit p m
    rw [a,b,FundSigned.sum] at op
    exact op

theorem run (add : Bool) (before : Words s p c) (member : Fields s m z)
    (top : p.toNat+60 ≤ 2^64) (sep : m.toNat+83 ≤ p.toNat) :
    ∃ t, applyChange add p m s = .ok () t ∧ Frame s t p ∧
      value t (p+12) = pack (delta add c.q z.q) ∧
      value t (p+28) = pack (delta add c.weight z.weight) ∧
      value t (p+44) = pack (delta add c.cash z.cash) := by
  have i : (p+12).toNat = p.toNat+12 := u64_add_ofNat_toNat_noWrap (k := 12) (by omega)
  have j : (p+28).toNat = p.toNat+28 := u64_add_ofNat_toNat_noWrap (k := 28) (by omega)
  have k : (p+44).toNat = p.toNat+44 := u64_add_ofNat_toNat_noWrap (k := 44) (by omega)
  have u : (m+43).toNat = m.toNat+43 := u64_add_ofNat_toNat_noWrap (k := 43) (by omega)
  have v : (m+59).toNat = m.toNat+59 := u64_add_ofNat_toNat_noWrap (k := 59) (by omega)
  have fq : Fits (p+12) := by unfold Fits;omega
  have fw : Fits (p+28) := by unfold Fits;omega
  have fc : Fits (p+44) := by unfold Fits;omega
  have fm : Fits (m+59) := by unfold Fits;omega
  obtain ⟨a,qty,one⟩ := part add fq before.qty member.qty
  obtain ⟨b,wt,two⟩ := part add fw
    ((one.other fw (by unfold Apart;omega)).trans before.wt)
    ((one.other (p := p+12) (q := m+43) (by unfold Fits;omega) (by unfold Apart;omega)).trans member.weight)
  obtain ⟨t,cash,three⟩ := part add fc
    ((two.other fc (by unfold Apart;omega)).trans
      ((one.other fc (by unfold Apart;omega)).trans before.funds))
    ((two.other fm (by unfold Apart;omega)).trans
      ((one.other fm (by unfold Apart;omega)).trans member.cash))
  refine ⟨t,?_,⟨?_,three.quiet.trans (two.quiet.trans one.quiet),
    three.level.trans (two.level.trans one.level)⟩,?_,?_,three.eq⟩
  · rw [applyChange,CollectSequence.bind qty,CollectSequence.bind wt,cash]
  · intro addr out
    rw [three.keep _ (by unfold Outside inSpanNat;omega),two.keep _ (by unfold Outside inSpanNat;omega),
      one.keep _ (by unfold Outside inSpanNat;omega)]
  · rw [three.other fq (by unfold Apart;omega),two.other fq (by unfold Apart;omega),one.eq]
  · rw [three.other fw (by unfold Apart;omega),two.eq]

end Program.TickAdjust
