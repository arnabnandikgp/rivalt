import PlacementBudgetResult

namespace Program.PlacementWeights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row requirement initial quantum unit)
open PlacementPreview (sound dimensions previewOK proposed)
open CollectContribution (weight price)
open CollectCeiling (charge)
variable {x : Row} {xs pre post : List Row} {cash fraction prior qty limit : Int}

def weights (xs : List Row) := (xs.map weight).sum

/-- Only the snapshot and leg bounds are needed. Siblings need not have
passed the separate check on the selected market's pending funding. -/
theorem row (ok : sound x = true) :
    weight x ≤ 10^27 ∧ (weight x : Int)*quantum = requirement x := by
  obtain ⟨leg,rates⟩ := PlacementPreview.soundIff.mp ok
  have size := ((CollectLeg.valid _).mp leg).1
  simp only [CollectRow.Rates,Portfolio.priceLimit,quantum] at rates
  have cap : price x ≤ 10^15 := by unfold price;omega
  have eq : (price x : Int) * quantum = x.price := by unfold price quantum;omega
  have im : (x.initial.toNat : Int) = x.initial := by omega
  have bound := Nat.mul_le_mul (Nat.mul_le_mul size cap) (by omega : x.initial.toNat ≤ 10000)
  refine ⟨bound,?_⟩
  rw [weight,CollectContribution.gross,requirement,Int.natCast_mul,Int.natCast_mul,im,
    Int.mul_assoc,Int.mul_comm x.initial,← Int.mul_assoc,
    Int.mul_assoc (x.leg.q.natAbs : Int) _ quantum,eq]

theorem many (ok : ∀ x ∈ xs, sound x = true) :
    weights xs ≤ xs.length * 10^27 ∧ (weights xs : Int)*quantum = (xs.map requirement).sum := by
  induction xs with
  | nil => simp [weights]
  | cons x xs ih =>
    obtain ⟨cap,eq⟩ := row (ok x (by simp))
    obtain ⟨small,all⟩ := ih (fun a h => ok a (by simp [h]))
    rw [show weights (x::xs) = weight x + weights xs by simp [weights],
      Int.natCast_add,Int.add_mul,eq,all,List.length_cons,List.map_cons,List.sum_cons]
    exact ⟨by omega,rfl⟩

theorem rounded (ok : ∀ x ∈ xs, sound x = true) (len : xs.length ≤ 16) :
    weights xs < 2^128 ∧ charge (weights xs) 10000000000 < 2^64 ∧
    (charge (weights xs) 10000000000 : Int) = initial xs := by
  have ⟨small,eq⟩ := many ok
  refine ⟨by omega,?_,?_⟩
  · unfold charge
    split <;> omega
  · rw [CollectCeiling.margin,eq,initial]

theorem lists (ok : dimensions (pre ++ x::post) cash fraction prior qty limit = true)
    (valid : previewOK x qty limit = true) :
    (pre ++ x::post).length ≤ 16 ∧ (∀ y ∈ pre ++ x::post, sound y = true) ∧
    (∀ y ∈ pre ++ proposed x qty limit::post, sound y = true) := by
  simp only [dimensions,Bool.and_eq_true,decide_eq_true_eq,List.all_eq_true] at ok
  have old := ok.2
  have rates := (PlacementPreview.soundIff.mp (old x (by simp))).2
  have changed := (Bool.and_eq_true _ _).mp valid
  have good : sound (proposed x qty limit) = true :=
    PlacementPreview.soundIff.mpr ⟨changed.2,rates⟩
  refine ⟨ok.1.1.2,old,?_⟩
  intro y member
  simp only [List.mem_append,List.mem_cons] at member
  rcases member with before|rfl|after
  · exact old y (by simp [before])
  · exact good
  · exact old y (by simp [after])

end Program.PlacementWeights
