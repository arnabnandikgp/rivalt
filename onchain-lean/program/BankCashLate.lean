import BankCashHost

namespace Program.BankCashLate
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
open BankFundOutcome CashReturn CashReload

theorem bump (p i : Ptr) : Only 6010 (Owner.bump p i) := by
  intro s c t err
  rw [OwnerProof.bumpStep] at err
  split at err <;> cases err
  rfl

theorem write (m l d : Ptr) : Only 6010 (CashCommit.write m l d) := by
  have both : Only 6010 (CashBump.both m l) :=
    BankFundOutcome.bind (bump _ _) (fun _ => bump _ _)
  intro s c t err
  simp only [CashCommit.write,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64] at err
  exact both _ _ _ err

theorem expectedVault {a : Balances} {wallet vault : Ptr}
    (ok : CashEntry.token a n w = some (wallet,vault)) :
    vault = expected a.funds.vault n w := by
  cases w <;> simp only [CashEntry.token,Transfer.move,expected,Bool.false_eq_true,ite_true,ite_false] at ok ⊢
  all_goals split at ok <;> simp_all

theorem commit {m l v old z : Ptr}
    (reload : t.readU64 (v+64) = z) (eq : z = expected old n w)
    (err : Cash.commit m l v (delta n w) (expected old n w) t = .err code post) :
    code = 6010 := by
  have call : Cash.commit m l v (delta n w) (expected old n w) = (do
      SolanaM.require ((← loadU64 v 64) == expected old n w) 6013
      CashCommit.write (AccountView.dataPtr m) l (delta n w)) := rfl
  have read : loadU64 v 64 t = .ok (expected old n w) t :=
    congrArg (fun a => SvmStep.ok a t) (reload.trans eq)
  rw [call,SetupDispatch.advance _ read,beq_self_eq_true] at err
  exact write (AccountView.dataPtr m) l (delta n w) t code post err

theorem late {wallet vault : Ptr}
    (ret : Return s t x y n w wallet vault) (im : Images s x r y)
    (ord : CashReturn.Order x) (auth : CashAccounts.authorized r (context y)) (tok : Tokens y) (spl : CashEntry.token (balances y) n w = some (wallet,vault))
    (err : endStep x y n w t = .err code post) :
    ¬ Counters (balances y) ∧ code = 6010 := by
  have same := expectedVault spl
  have reload := (CashReload.read ret.reload.v im.vs).value
  have spec := CashCommit.run (CashReturn.funds ret.toPaid im ord) n w wallet _ _ rfl reload
  rw [endStep,SetupDispatch.advance _ (CashReload.recheck ret.reload tok),
    CashRoute.complete,CashTail.tail] at err
  cases step : Cash.commit x.m (AccountView.dataPtr x.l) (AccountView.dataPtr x.v)
      (delta n w) (expected (balances y).funds.vault n w) t with
  | ok a u =>
    cases a
    have fields := CashOutput.stored (CashReturn.view ret im ord auth) im.ms im.ls (spec.committed step).2 rfl
    obtain ⟨_,done,_⟩ := CashFields.run fields n w
    simp only [Bind.bind,SolanaM.bind,step,done] at err
    contradiction
  | err c u =>
    simp only [Bind.bind,SolanaM.bind,step] at err
    cases err
    refine ⟨?_,commit reload same step⟩
    intro inc
    obtain ⟨_,ok⟩ := spec.complete ⟨same,inc⟩
    rw [step] at ok
    contradiction

end Program.BankCashLate
