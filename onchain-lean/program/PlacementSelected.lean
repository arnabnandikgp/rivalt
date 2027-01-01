import PlacementExposure

namespace Program.PlacementSelected
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame)
open PlacementAppend (Balance Input)
open PlacementExposure (Reads)
open PlacementBudgetModel (Terms)
open PlacementCostModel (signed)
open PlacementPortfolio (projected selected quote)
open PlacementPreview (sound proposed)
open Portfolio (Row quantum unit)
open CollectSequence (bind)
variable {s : SvmState} {p slot a cash frac prior fee n q m l r : Ptr}
    {x : Row} {pre post : List Row} {qty limit gen : Int} {short buy reduce : Bool}

theorem reorder {y : Row} (ok : ∀ z ∈ pre ++ y::post, sound z = true) :
    ∀ z ∈ y::(pre ++ post), sound z = true := by
  intro z mem
  apply ok
  simp only [List.mem_cons,List.mem_append] at mem ⊢
  grind

theorem prepare (h : Space p) (before : Balance s p (pre ++ post))
    (data : Input s p slot a n m r short x)
    (ok : Terms cash.toNat prior.toNat frac.toNat pre post x qty limit gen reduce)
    (lots : signed q.toNat buy = qty) (atLimit : (l.toNat : Int)*quantum = limit) :
    ∃ t, selected p slot a n m r q l frac short buy s = .ok () t ∧ Frame s t p ∧
      PlacementBudgetRead.Inputs t p pre post x qty limit frac.toNat := by
  obtain ⟨len,old,next⟩ := PlacementWeights.lists ok.scope ok.valid
  obtain ⟨_,lo,hi,_,top,_⟩ := PlacementPreview.scale ok.scope
  have cap : q.toNat ≤ 10^8 := by unfold signed at lots;split at lots <;> omega
  have price : l.toNat ≤ 10^15 := by
    unfold Portfolio.priceLimit at top
    unfold quantum at atLimit
    omega
  have good := old x (by simp)
  have len' (y : Row) : (y::(pre ++ post)).length ≤ 16 := by
    simp only [List.length_cons,List.length_append] at len ⊢
    omega
  have size := PlacementExposure.magnitude data.size data.sign good cap lots limit
  obtain ⟨u,one,fr,kept,im⟩ := PlacementAdjust.update h before (reorder next) (len' _)
    size data.price data.rate
  obtain ⟨v,two,fr2,paid,hold,claim⟩ := PlacementAppend.step h (data.move fr) kept
    (reorder old) (len' _)
  obtain ⟨t,last,fr3,inputs⟩ := PlacementComplete.run h paid (hold.trans im) claim good
    (data.scaled good) cap price lots atLimit frac
  rw [selected,bind one,bind two]
  exact ⟨t,last,(fr.thenDo fr2).thenDo fr3,inputs⟩

theorem run (h : Space p) (before : Balance s p (pre ++ post)) (data : Reads s p slot a x)
    (ok : Terms cash.toNat prior.toNat frac.toNat pre post x qty limit gen reduce)
    (lots : signed q.toNat buy = qty) (atLimit : (l.toNat : Int)*quantum = limit)
    (fee : Ptr) (restricted : Bool) :
    ∃ t, Frame s t p ∧ quote p slot a cash frac prior fee q l buy restricted reduce s =
      PlacementBudgetRead.output t (PlacementPreview.reserve cash.toNat frac.toNat
        prior.toNat pre post x qty limit fee.toNat gen restricted reduce) := by
  obtain ⟨t,op,fr,inputs⟩ := prepare h before data.input ok lots atLimit
  refine ⟨t,fr,?_⟩
  have done := PlacementBudgetRead.run ok inputs fee restricted
  exact (bind op (fun _ => PlacementBudget.reserve p cash prior fee restricted reduce)).trans done

end Program.PlacementSelected
