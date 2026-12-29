import BankFinalizeEpoch

namespace Program.BankFinalizeChain
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}

/-! The cap is required once at the first refresh. Subsequent calls
derive it from the actual funding data even though the row changes from
slot 4 on refresh to slot 3 on finalization. -/
variable {z final : SvmState} {addr : Ptr} {accounts : List SerializedAccSpec} {env : Env}
    (h : BankObservationRuntime.Runtime s p xs len e keys lookup) (n : xs.length = 6)
    (cfg : FundConfig.Valid (row s p xs 4))
    (first : Observe.entry p s = .ok () t) (timely : e.clock.time ≤ BankBoundary.deadline (row s p xs 3))
    (next : BankBoundaryPair.Handoff t u p q xs ys)
    (g : BankObservationRuntime.Runtime u q ys size e' keys' lookup') (count : ys.length = 6)
    (second : Observe.entry q u = .ok () v) (late : BankBoundary.deadline (row s p xs 3) < e'.clock.time)
    (risk : (row z addr accounts 2).data = (row v q ys 3).data)
    (fund : (row z addr accounts 3).data = (row v q ys 4).data)
    (close : BankFinalize.Input z addr accounts env)

include h n cfg first timely next g count second late risk fund close

theorem decision : (∃ final, Fund.entry addr z = .ok () final) ↔
    ∃ out, BankMarkFinish.Contract env (row t p xs 3) (rows z addr accounts)
      (message z addr accounts 16) out :=
  BankMarkChain.decision h n first timely next g count second late risk fund
    (linked close (BankFinalizeCap.two h n first next g count second cfg fund))

theorem committed (ok : Fund.entry addr z = .ok () final) :
    BankFinalizeEpoch.Progress z final addr accounts ∧
      ∃ out, BankMarkFinish.Contract env (row t p xs 3) (rows z addr accounts)
        (message z addr accounts 16) out ∧ Result z final addr accounts out := by
  have cap := BankFinalizeCap.two h n first next g count second cfg fund
  obtain ⟨out,rule,post⟩ :=
    BankMarkChain.committed (y := rows z addr accounts) (slots := slots addr accounts)
      (env := env) (ix := message z addr accounts 16) h n first timely next g count second late risk fund (linked close cap) ok
  exact ⟨BankFinalizeEpoch.progress close cap ok,out,rule,BankFinalizeResult.result (out := out) close post⟩

end Program.BankFinalizeChain
