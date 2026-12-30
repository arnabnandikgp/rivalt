import BankPaidCode

namespace Program.BankGateCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

theorem read {α : Type} {op : SolanaM α} {x : α} {next : α → SolanaM Unit}
    {result : Option Ptr} (ok : op s = .ok x t)
    (rest : outcome (next x t) = result) : outcome ((op >>= next) s) = result := by
  simp only [Bind.bind,SolanaM.bind,ok,rest]

theorem gateThen {b : Bool} {P : Prop} [Decidable P] {next : Unit → SolanaM Unit}
    {result : Option Ptr} (eq : b = true ↔ P)
    (rest : P → outcome (next () s) = result) :
    outcome ((SolanaM.require b code >>= next) s) = if P then result else some code := by
  by_cases yes : P
  · rw [ite_eq_left yes,eq.mpr yes];exact rest yes
  · rw [ite_eq_right yes,Bool.eq_false_iff.mpr (mt eq.mp yes)]
    rfl

theorem success {op : SolanaM Unit} (step : op s = .ok () t) : outcome (op s) = none := by
  rw [step];rfl

end Program.BankGateCode
