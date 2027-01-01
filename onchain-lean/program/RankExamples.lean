import RankValidate
import RankPages

namespace Program.RankExamples
open RankOffer (better)
open RankMenu (legal)
open RankPages (select)
open RankChoice (Offer)

theorem ties :
    better true 99 100 1 0 2 3 0 0 = true ∧
    better false 99 100 1 0 2 3 0 0 = false ∧
    better true 100 100 0 0 3 1 2 0 = true ∧
    better true 100 100 1 0 2 0 2 1 = true ∧
    better false 100 100 1 2 0 2 0 1 = true ∧
    better true 100 100 2 1 0 1 2 0 = true ∧
    better false 100 100 1 2 0 1 2 0 = false := by decide

theorem splits :
    legal 3 3 1 0 2 = true ∧
    legal 2 3 1 0 2 = false ∧
    legal 3 3 1 1 1 = false ∧
    legal 3 1 0xffffffffffffffff 2 0 = false ∧
    legal 2 0xffffffffffffffff 0xfffffffffffffffe 1 0 = true := by decide

/-- Only the more expensive quote has a supplied page. -/
theorem noSubstitute :
    let cheap : Offer := ⟨99, 1, 0, 0⟩
    let dear : Offer := ⟨100, 0, 1, 0⟩
    select true [dear,cheap] (fun o => if o.a == 1 then [7] else [8]) [8] =
      .missing cheap := by rfl

end Program.RankExamples
