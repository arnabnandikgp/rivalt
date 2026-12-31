import PlacementAppend

namespace Program.PlacementAdjust
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame)
open PlacementWeights (weights)
open PlacementLoss (losses)
open PlacementPreview (sound)
open PlacementAppend (Balance)
open CollectSequence (bind)
open WideMemory (value)
open WideDivide (pack)
open Portfolio (Row quantum)
variable {s : SvmState} {p n m r fraction : Ptr} {x : Row} {xs : List Row}

theorem update (h : Space p) (before : Balance s p xs)
    (ok : ∀ y ∈ x::xs, sound y = true) (len : (x::xs).length ≤ 16)
    (size : n.toNat = x.leg.q.natAbs) (price : m.toNat = CollectContribution.price x)
    (rate : r.toNat = x.initial.toNat) :
    ∃ t, PlacementTotals.update p n m r s = .ok () t ∧ Frame s t p ∧ Balance t p xs ∧
      value t (p+16) = weights (x::xs) := by
  have weightEq : n.toNat*m.toNat*r.toNat = CollectContribution.weight x := by
    rw [size,price,rate];rfl
  have bound := (PlacementWeights.row (ok x (by simp))).1
  obtain ⟨u,a1,w⟩ := PlacementMark.weight s (h.fit 1) n m r (by omega)
  rw [weightEq] at w
  obtain ⟨t,a2,im⟩ := WideOperation.add u (h.fit 1) p (p+16)
  have cap := (PlacementWeights.rounded ok len).1
  have more : weights (x::xs) = weights xs + CollectContribution.weight x := by
    simp [weights,Nat.add_comm]
  have old : value u p = weights xs := (w.other (h.fit 0) (h.sep 1 0)).trans before.weighted
  have inc : value u (p+16) = CollectContribution.weight x := w.eq
  rw [old,inc,← more,Nat.mod_eq_of_lt cap] at im
  have out := w.append im
  refine ⟨t,?_,h.step 1 out,⟨(out.other (h.fit 0) (h.sep 1 0)).trans before.weighted,
    (out.other (h.fit 3) (h.sep 1 3)).trans before.debit⟩,im.eq⟩
  erw [PlacementTotals.update,bind a1]
  exact a2

def credit (p fraction : Ptr) : SolanaM Unit := do
  if fraction != 0 then
    Wide.set (p+80) fraction 0
    PlacementTotals.deduct (p+48) (p+80)

theorem fractional (s : SvmState) (h : Space p) (fraction : Ptr) :
    ∃ t, credit p fraction s = .ok () t ∧ Frame s t p ∧
      value t (p+48) = value s (p+48) - fraction.toNat ∧
      value t p = value s p ∧ value t (p+16) = value s (p+16) ∧
      value t (p+32) = value s (p+32) := by
  by_cases zero : fraction = 0
  · subst fraction
    exact ⟨s,rfl,⟨fun _ _ => rfl,rfl,rfl⟩,rfl,rfl,rfl,rfl⟩
  obtain ⟨u,a,f⟩ := WideOperation.set s (h.fit 5) fraction 0
  obtain ⟨t,b,out⟩ := PlacementDebit.take u (h.fit 3) (p+80)
  have paid : value u (p+80) = fraction.toNat := by
    have := f.eq
    simpa only [FundScratch.cell,WideValue.join,show (0:Ptr).toNat = 0 by rfl,Nat.mul_zero,Nat.add_zero] using this
  rw [f.other (h.fit 3) (h.sep 5 3),paid] at out
  refine ⟨t,?_,(h.step 5 f).thenDo (h.step 3 out),out.eq,
    (out.other (h.fit 0) (h.sep 3 0)).trans (f.other (h.fit 0) (h.sep 5 0)),
    (out.other (h.fit 1) (h.sep 3 1)).trans (f.other (h.fit 1) (h.sep 5 1)),
    (out.other (h.fit 2) (h.sep 3 2)).trans (f.other (h.fit 2) (h.sep 5 2))⟩
  erw [credit,ite_eq_left (by simp [zero]),bind a]
  exact b

end Program.PlacementAdjust
