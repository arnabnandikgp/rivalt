import PlacementArea

namespace Program.PlacementAppend
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame Layout)
open PlacementWeights (weights)
open PlacementLoss (losses)
open PlacementPreview (sound)
open PlacementTotals (start)
open CollectSequence (bind)
open WideMemory (value)
open WideDivide (pack)
open Portfolio (Row quantum)
variable {s t : SvmState} {p a slot n m r : Ptr} {x : Row} {xs : List Row} {short : Bool}

structure Balance (s : SvmState) (p : Ptr) (xs : List Row) : Prop where
  weighted : value s p = weights xs
  debit : value s (p+48) = losses xs

structure Input (s : SvmState) (p slot a n m r : Ptr) (short : Bool) (x : Row) : Prop where
  area : Layout p slot a
  fields : PlacementClaim.Fields s slot a x
  size : n.toNat = x.leg.q.natAbs
  sign : short = true ↔ x.leg.q < 0
  price : m.toNat = CollectContribution.price x
  rate : r.toNat = x.initial.toNat

theorem Input.scaled (data : Input s p slot a n m r short x) (ok : sound x = true) :
    (m.toNat : Int)*quantum = x.price := by
  have rates := (PlacementPreview.soundIff.mp ok).2
  unfold CollectRow.Rates quantum at rates
  rw [data.price]
  unfold CollectContribution.price quantum
  omega

theorem Input.move (data : Input s p slot a n m r short x) (step : Frame s t p) :
    Input t p slot a n m r short x :=
  {data with fields := step.fields data.area data.fields}

theorem limits (ok : ∀ y ∈ xs, sound y = true) :
    losses xs ≤ xs.length*(5*10^32) := by
  induction xs with
  | nil => simp [losses]
  | cons y ys ih =>
    have := (PlacementMark.limits (ok y (by simp))).2
    have := ih (fun z h => ok z (by simp [h]))
    rw [show losses (y::ys) = PlacementLoss.loss y + losses ys by simp [losses],
      List.length_cons]
    omega

theorem reset (s : SvmState) (h : Space p) :
    ∃ t, start p s = .ok () t ∧ Frame s t p ∧ Balance t p [] := by
  obtain ⟨u,a,first⟩ := WideOperation.set s (h.fit 0) 0 0
  obtain ⟨t,b,last⟩ := WideOperation.set u (h.fit 3) 0 0
  change Wide.set p 0 0 s = _ at a
  rw [start,bind a]
  exact ⟨t,b,(h.step 0 first).thenDo (h.step 3 last),
    (last.other (h.fit 0) (h.sep 3 0)).trans first.eq,last.eq⟩

theorem step (h : Space p) (data : Input s p slot a n m r short x)
    (before : Balance s p xs) (ok : ∀ y ∈ x::xs, sound y = true) (len : (x::xs).length ≤ 16) :
    ∃ t, PlacementTotals.append p slot a n m r short s = .ok () t ∧ Frame s t p ∧
      Balance t p (x::xs) ∧ value t (p+16) = value s (p+16) ∧
      value t (p+64) = pack (Rivalt.Risk.claim x.leg x.price x.index) := by
  have good := ok x (by simp)
  have weightEq : n.toNat*m.toNat*r.toNat = CollectContribution.weight x := by
    rw [data.size,data.price,data.rate];rfl
  have bound := (PlacementWeights.row good).1
  obtain ⟨u,a1,w⟩ := PlacementMark.weight s (h.fit 5) n m r (by omega)
  rw [weightEq] at w
  obtain ⟨v,a2,im⟩ := WideOperation.add u (h.fit 0) p (p+80)
  have cap := (PlacementWeights.rounded ok len).1
  have more : weights (x::xs) = weights xs + CollectContribution.weight x := by
    simp [weights,Nat.add_comm]
  have old : value u p = weights xs := (w.other (h.fit 0) (h.sep 5 0)).trans before.weighted
  have inc : value u (p+80) = CollectContribution.weight x := w.eq
  rw [old,inc,← more,Nat.mod_eq_of_lt cap] at im
  have first := (h.step 5 w).thenDo (h.step 0 im)
  obtain ⟨y,a3,c⟩ := PlacementClaim.run data.area.below (data.move first).fields
    (data.scaled good) data.size data.sign
  have prior : value y (p+48) = losses xs :=
    (c.other (h.fit 3) (h.sep 4 3)).trans ((im.other (h.fit 3) (h.sep 0 3)).trans
      ((w.other (h.fit 3) (h.sep 5 3)).trans before.debit))
  have next : losses (x::xs) = losses xs + PlacementLoss.loss x := by simp [losses,Nat.add_comm]
  have fit : losses (x::xs) < 2^128 := by have := limits ok;omega
  have cap := (PlacementMark.limits good).1
  obtain ⟨t,a4,net⟩ := PlacementDebit.add (h.fit 3) c.eq (by omega)
    (by change value y (p+48)+PlacementLoss.loss x < _;rw [prior,← next];exact fit)
  change WideMemory.Stored _ _ (p+48) (value y (p+48) + PlacementLoss.loss x) at net
  rw [prior,← next] at net
  have keep := (net.other (h.fit 1) (h.sep 3 1)).trans ((c.other (h.fit 1) (h.sep 4 1)).trans
    ((im.other (h.fit 1) (h.sep 0 1)).trans (w.other (h.fit 1) (h.sep 5 1))))
  refine ⟨t,?_,(first.thenDo (h.step 4 c)).thenDo (h.step 3 net),
    ⟨(net.other (h.fit 0) (h.sep 3 0)).trans ((c.other (h.fit 0) (h.sep 4 0)).trans im.eq),
      net.eq⟩,keep,(net.other (h.fit 4) (h.sep 3 4)).trans c.eq⟩
  erw [PlacementTotals.append,bind a1,bind a2,bind a3]
  exact a4

end Program.PlacementAppend
