import BankFinalizeResult

namespace Program.BankFinalizeCap
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize

/-! The bound comes from the first input funding record. Neither
publication nor a privilege change across bank calls can raise it. -/
theorem carry (same : r.data = (row s p xs 4).data)
    (bound : FundConfig.Valid (row s p xs 4)) : FundConfig.Valid r :=
  FundConfig.retained bound (congrArg (List.take 53) same)

theorem retained (h : BankObservationRuntime.Runtime s p xs len e keys lookup)
    (n : xs.length = 6) (ok : Observe.entry p s = .ok () t)
    (cfg : FundConfig.Valid (row s p xs 4)) : FundConfig.Valid (row t p xs 4) := by
  have result := BankBoundaryReceipt.committed h n ok
  have width := result.valid
  have pos := result.position
  have fieldEq := result.same 51 2 (by omega)
  have cap : read (row t p xs 4).data 51 2 = read (row s p xs 4).data 51 2 := congrArg decode fieldEq
  rw [FundConfig.Valid,FundConfig.cap,cap,← FundConfig.cap]
  exact cfg

theorem two (h : BankObservationRuntime.Runtime s p xs len e keys lookup) (n : xs.length = 6)
    (first : Observe.entry p s = .ok () t)
    (next : BankBoundaryPair.Handoff t u p q xs ys)
    (g : BankObservationRuntime.Runtime u q ys size e' keys' lookup') (count : ys.length = 6)
    (second : Observe.entry q u = .ok () v)
    (cfg : FundConfig.Valid (row s p xs 4)) (fund : r.data = (row v q ys 4).data) :
    FundConfig.Valid r :=
  carry fund (retained g count second (carry next.fund (retained h n first cfg)))

end Program.BankFinalizeCap
