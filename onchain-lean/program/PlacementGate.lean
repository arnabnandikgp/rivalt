import PlacementDraft

/-! Scalar pricing guards. The existing portfolio has been loaded
and checked, including order-independent risk limits on every row. -/
namespace Program.PlacementGate
open LeanSVM

@[inline] def terms (cash fraction prior lots limit generation : Ptr) : Bool :=
  cash <= 1000000000000000 && fraction < 1000000000000 &&
  (fraction == 0 || cash < 1000000000000000) && prior <= cash &&
  lots > 0 && lots <= 100000000 && limit > 0 && limit <= 1000000000000000 && generation > 0

@[inline] def allowed (old lots : Ptr) (buy reduce : Bool) : Bool :=
  !reduce || (PlacementPortfolio.size old != 0 && PlacementDraft.short old == buy && lots <= PlacementPortfolio.size old)

@[inline] def check (slot cash fraction prior lots limit generation : Ptr)
    (buy reduce : Bool) : SolanaM Unit := do
  SolanaM.require (terms cash fraction prior lots limit generation) 6012
  SolanaM.require (allowed (← loadU64 slot 4) lots buy reduce) 6012

@[inline] def single (p slot snap cash fraction prior fee lots limit generation : Ptr)
    (buy restricted reduce : Bool) : SolanaM Ptr := do
  check slot cash fraction prior lots limit generation buy reduce
  PlacementDraft.check p slot snap lots limit buy
  PlacementTotals.start p
  PlacementPortfolio.quote p slot snap cash fraction prior fee lots limit buy restricted reduce

end Program.PlacementGate
