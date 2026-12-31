import PlacementAdjust

namespace Program.PlacementComplete
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame)
open PlacementWeights (weights)
open PlacementLoss (losses)
open PlacementPreview (sound proposed)
open PlacementAppend (Balance)
open PlacementBudgetRead (Inputs)
open PlacementCostModel (signed)
open CollectSequence (bind)
open WideMemory (value)
open WideDivide (pack)
open Portfolio (Row quantum)
variable {s : SvmState} {p q m l fraction : Ptr} {x : Row} {pre post : List Row}
    {qty limit : Int} {buy : Bool}

theorem order (pre post : List Row) (x : Row) :
    weights (x::(pre ++ post)) = weights (pre ++ x::post) ∧
    losses (x::(pre ++ post)) = losses (pre ++ x::post) := by
  simp only [weights,losses,List.map_append,List.map_cons,List.sum_cons,List.sum_append]
  omega

theorem run (h : Space p) (before : Balance s p (x::(pre ++ post)))
    (after : value s (p+16) = weights (proposed x qty limit::(pre ++ post)))
    (balance : value s (p+64) = pack (Rivalt.Risk.claim x.leg x.price x.index))
    (ok : sound x = true) (price : (m.toNat : Int)*quantum = x.price)
    (size : q.toNat ≤ 10^8) (cap : l.toNat ≤ 10^15)
    (lots : signed q.toNat buy = qty) (atLimit : (l.toNat : Int)*quantum = limit)
    (fraction : Ptr) :
    ∃ t, PlacementTotals.finish p q m l fraction buy s = .ok () t ∧ Frame s t p ∧
      Inputs t p pre post x qty limit fraction.toNat := by
  obtain ⟨u,op,adv⟩ := PlacementAdverse.run (h.fit 2) (h.fit 4) (h.sep 2 4) balance
    ok price size cap buy
  rw [lots,atLimit] at adv
  obtain ⟨t,last,step,net,im,next,change⟩ := PlacementAdjust.fractional u h fraction
  have keep : value u (p+48) = losses (pre ++ x::post) :=
    (adv.other (h.fit 3) (h.sep 2 3)).trans (before.debit.trans (order _ _ _).2)
  refine ⟨t,?_,(h.step 2 adv).thenDo step,im.trans ((adv.other (h.fit 0) (h.sep 2 0)).trans
    (before.weighted.trans (order _ _ _).1)),
    next.trans ((adv.other (h.fit 1) (h.sep 2 1)).trans (after.trans (order _ _ _).1)),
    change.trans adv.eq,?_⟩
  · erw [PlacementTotals.finish,bind op]
    exact last
  · rw [net,keep,PlacementLoss.net]
    omega

end Program.PlacementComplete
