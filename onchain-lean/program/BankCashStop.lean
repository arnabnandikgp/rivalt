import BankCashLate

namespace Program.BankCashStop
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute CashReturn

def Stop (s t : SvmState) (x : Slots) (y : Rows) (n : Ptr) (w : Bool) (code : Ptr)
    (post : SvmState) :=
  (¬ Ready (balances y) n w ∧ gate x n w t = .err code post) ∨
  (Ready (balances y) n w ∧
    ((CashEntry.token (balances y) n w = none ∧ transfer x n w t = .err code post) ∨
      ∃ u wallet vault, transfer x n w t = .ok () u ∧
        CashEntry.token (balances y) n w = some (wallet,vault) ∧
        CashReturn.Return s u x y n w wallet vault ∧
        endStep x y n w u = .err code post ∧ ¬ Counters (balances y) ∧ code = 6010))

theorem failed (im : Images s x r y) (ord : CashReturn.Order x) (fr : Frame s t used)
    (auth : CashAccounts.authorized r (context y)) (tok : Tokens y)
    (rule : CashScalar.Rule s t x y n w) (bad : scalar x n w t = .err code post) :
    Stop s t x y n w code post := by
  have plan := CashProjection.readback im ord.ml fr
  have vault : t.readU64 (AccountView.dataPtr x.v+64) = (balances y).funds.vault :=
    congrArg Custody.State.vault plan
  have pass (u : SvmState) : gate x n w t = .ok () u ↔ Ready (balances y) n w ∧ u = t := by
    rw [gate,CashPlan.admit,plan]
    rfl
  rw [scalar] at bad
  cases first : gate x n w t with
  | err c z =>
    simp only [Bind.bind,SolanaM.bind,first] at bad
    cases bad
    refine .inl ⟨?_,first⟩
    intro ready
    have yes := (pass t).mpr ⟨ready,rfl⟩
    rw [first] at yes
    contradiction
  | ok a z =>
    cases a
    obtain ⟨ready,eq⟩ := (pass _).mp first
    subst z
    have read : loadU64 (AccountView.dataPtr x.v) 64 t = .ok (balances y).funds.vault t :=
      congrArg (fun a => SvmStep.ok a t) vault
    rw [SetupDispatch.advance _ first,SetupDispatch.advance _ read] at bad
    refine .inr ⟨ready,?_⟩
    cases step : transfer x n w t with
    | err c z =>
      simp only [Bind.bind,SolanaM.bind,step] at bad
      cases bad
      refine .inl ⟨?_,rfl⟩
      cases spl : CashEntry.token (balances y) n w with
      | none => rfl
      | some bb =>
        obtain ⟨_,yes⟩ := (rule ready).complete (by rw [spl];rfl)
        rw [step] at yes
        contradiction
    | ok a u =>
      cases a
      obtain ⟨_,wallet,v,spl,ret⟩ := (rule ready).committed step
      simp only [Bind.bind,SolanaM.bind,step] at bad
      refine .inr ⟨u,wallet,v,rfl,spl,ret,bad,?_⟩
      exact BankCashLate.late ret im ord auth tok spl bad

end Program.BankCashStop
