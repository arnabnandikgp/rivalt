import FillCheckRule

namespace Program.FillExamples
open FillAmount (fee accepts grossLimit)

/-- The two legs individually round to a one-atom charge, but their
combined charge is also one atom. Buy and sell limits are inclusive. -/
theorem sides :
    fee 2500 = 1 ∧ fee 5000 = 1 ∧ fee 5001 = 2 ∧
    accepts true 2 5001 1 1 0 1 2500 0 2500 = true ∧
    accepts true 2 5000 1 1 0 1 2500 0 2500 = false ∧
    accepts false 2 4999 1 1 0 1 2500 0 2500 = true ∧
    accepts false 2 5000 1 1 0 1 2500 0 2500 = false ∧
    accepts true 2 5003 1 1 0 1 2500 0 2501 = false ∧
    accepts true 2 5003 2 1 0 1 2500 0 2501 = true := by decide

theorem bounds :
    accepts true 3 4 1 1 1 1 1 1 1 = false ∧
    accepts true 1 4 1 1 0 0 1 1 0 = false ∧
    accepts true 1 4 1 0xffffffffffffffff 2 0 1 1 0 = false ∧
    accepts true 2 4 1 1 1 0 0xffffffffffffffff 2 0 = false ∧
    accepts false 200000000 0 200000000000 200000000 0 0 1000000000000000 0 0 = true ∧
    accepts false 200000001 0 200000000000 200000001 0 0 1000000000000000 0 0 = false ∧
    grossLimit true 5000 4999 = false ∧ grossLimit false 5000 5001 = false := by decide

end Program.FillExamples
