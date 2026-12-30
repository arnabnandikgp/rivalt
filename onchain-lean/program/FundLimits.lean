import FundRate

namespace Program.FundLimits
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch OwnerEvents FundDepth FundSpec FundScratch

def limits (p q bps : Ptr) : SolanaM Unit := do
  Wide.times (p+48) (q+32) bps
  Fund.deviation (p+64) (q+32) (p+16) (p+48)
  Fund.deviation (p+64) (q+32) (p+32) (p+48)
  FundRate.compute p q

structure Prices (s : SvmState) (p q : Ptr) (x : Depth) : Prop where
  m : value s (q+32) = mid x
  b : value s (p+16) = bid x
  a : value s (p+32) = ask x

variable {s t : SvmState} {p q bps : Ptr} {x : Depth} {n : Nat}

theorem Prices.after (r : Prices s p q x) (h : Layout p q) {v : Nat}
    (i : Nat) (w : Stored s t (cell p q i) v)
    (bd : i < 9 := by decide) (m : i ≠ 8 := by decide) (b : i ≠ 1 := by decide)
    (a : i ≠ 2 := by decide) : Prices t p q x :=
  ⟨(w.other (h.fit 8) (h.sep i 8 bd (by decide) m)).trans r.m,
    (w.other (h.fit 1) (h.sep i 1 bd (by decide) b)).trans r.b,
    (w.other (h.fit 2) (h.sep i 2 bd (by decide) a)).trans r.a⟩

theorem run (h : Layout p q) (r : Prices s p q x) (k : bps.toNat = x.deviation)
    (f : Fields x) (m : Minimal x) (o : Ordered x) :
    Spec s (limits p q bps) (Within x) (fun t => FundRate.Output s t q (result x)) := by
  have hm := (midBound f).2
  have hc := capBound f
  obtain ⟨hb,ha⟩ := quoteBounds f o
  obtain ⟨u,mul,c⟩ := WideOperation.times s (h.fit 3) (q+32) bps
  rw [r.m,k,Nat.mul_comm,← cap,Nat.mod_eq_of_lt (by omega : cap x < 2^128)] at c
  have a := r.after h 3 c
  have step := FundDeviation.deviation u (q+32) (p+16) (h.fit 4) (h.fit 3) (h.sep 4 3)
    (by rw [a.b];exact hb) (by rw [a.m];exact hm)
  have count : value u (cell p q 3) = cap x := c.eq
  rw [a.b,a.m,count] at step
  unfold limits
  apply FundSpec.skip mul
  apply step.seq
  intro v first d
  have b := a.after h 4 d
  have next := FundDeviation.deviation v (q+32) (p+32) (h.fit 4) (h.fit 3) (h.sep 4 3)
    (by rw [b.a];exact ha) (by rw [b.m];exact hm)
  have eq : value v (cell p q 3) = cap x := (d.other (h.fit 3) (h.sep 4 3)).trans count
  rw [b.a,b.m,eq] at next
  have last : ∀ w, gap (ask x) (mid x)*10000 ≤ cap x →
      Stored v w (p+64) (gap (ask x) (mid x)*10000) →
      Spec w (FundRate.compute p q) True (fun t => FundRate.Output s t q (result x)) := by
    intro w second e
    have z := b.after h 4 e
    obtain ⟨post,op,res⟩ := FundRate.run h ⟨f,m,o,first,second⟩ z.m z.b z.a
    exact build (F := fun t => FundRate.Output s t q (result x)) op
      (res.start ((stored c (h.below 3)).thenTail ((stored d (h.below 4)).thenTail (stored e (h.below 4)))))
  exact (next.seq last).map (by simp) (fun _ _ final => final)

end Program.FundLimits
