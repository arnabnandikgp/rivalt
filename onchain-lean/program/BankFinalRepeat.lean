import BankFinalPrefix

namespace Program.BankFinalRepeat
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundingWire FundFinalAdmission FundFinalRoute
open BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len size code mp ap fp xp old : Ptr}
    {xs ys : List SerializedAccSpec} {e e' : Env} {keys keys' : Nat → Key}
    {m a f x : Raw} {c : RiskWire.Clock} {requested : Nat}
open BankFundRuntime BankFinalForm BankFinalize FundFinalInput BankFundContext
open BankFinalPrefix

theorem count (h : Finalizer s p xs 16 e keys)
    (ok : Fund.entry p s = .ok () t) : xs.length ≠ 8 := by
  intro n
  rw [BankSampleForm.malformed h.serialized n (fun bad => by have := bad.1;contradiction)] at ok
  contradiction

theorem restored (h : Finalizer s p xs 16 e keys) (cfg : Configured s p xs 16)
    (ok : Fund.entry p s = .ok () t) :
    BankFundContext.context (row t p xs 2) (row t p xs 3) (row t p xs 4) = none := by
  have n := count h ok
  have receipt := BankEpochReset.reset h cfg n ok
  have result := BankCloseValue.settled h cfg n ok
  have aligned : word (row t p xs 4) 42 = word (row t p xs 2) 197 := by
    rw [word,word,receipt.progress.accumulator,receipt.progress.risk]
  have lim := result.limit
  have due := BankFinalDecision.accepted h cfg n ok
  have ready : (config (row s p xs 3)).seconds ≤ int (row s p xs 2) 205 8 :=
    due.1.2.2.2.1.2.1
  have adjacent := receipt.adjacent
  unfold FundContext.start at adjacent
  unfold BankFundContext.context
  rw [ite_eq_left aligned]
  exact ite_eq_left ⟨by omega,lim⟩

theorem replay (h : Finalizer s p xs 16 e keys) (cfg : Configured s p xs 16)
    (first : Fund.entry p s = .ok () t)
    (later : Finalizer u q ys 16 e' keys') (adm : Admitted u q ys e' keys')
    (risk : (row u q ys 2).data = (row t p xs 2).data)
    (fund : (row u q ys 3).data = (row t p xs 3).data)
    (acc : (row u q ys 4).data = (row t p xs 4).data)
    (old : BankFinalizeEpoch.request u q ys = BankFinalizeEpoch.request s p xs) :
    ∃ scratch, Fund.entry q u = .err 6031 scratch ∧ traceOf scratch = traceOf u ∧
      OwnerReceipt.visible u (Fund.entry q u) = u := by
  have n := count h first
  have done := BankEpochReset.reset h cfg n first
  have bound : Configured u q ys 16 := fun _ _ => FundConfig.retained done.cap (congrArg (List.take 53) fund)
  have valid := restored h cfg first
  have passed : BankFundContext.context (row u q ys 2) (row u q ys 3) (row u q ys 4) = none := by
    unfold BankFundContext.context config word byte int
    rw [risk,fund,acc]
    exact valid
  apply BankFinalPrefix.refused later bound adm
  rw [Early,BankFundContext.expected,passed,old,risk,done.progress.risk]
  simp

end Program.BankFinalRepeat
