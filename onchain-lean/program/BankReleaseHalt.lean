import BankReleaseConservation

namespace Program.BankReleaseHalt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseRun
open BankReleaseTail (Clean Fresh flag)
open scoped Classical
variable {ctx count n extra left right : Ptr} {b : ReleaseRoute.Slots} {e : Governance.Env}
    {addr : RiskWire.Keys} {fin dst z : SvmState}

/-- The actual stopping call and attempted state. An extra read-only
prefix key can survive payment and collection but never reach migration. -/
def Halt (s post : SvmState) (b : ReleaseRoute.Slots) (n count extra code : Ptr) :=
  ReleaseRoute.start b count s = .err code post ∨
    ∃ ctx t, ReleaseRoute.start b count s = .ok ctx t ∧
      (ReleaseRoute.pay b ctx n t = .err code post ∨
        ∃ left right u, ReleaseRoute.pay b ctx n t = .ok (left,right) u ∧
          (ReleaseEnd.collect b ctx u = .err code post ∨
            ∃ z, ReleaseEnd.collect b ctx u = .ok () z ∧
              ((extra ≠ 0 ∧ code = 6028 ∧ post = z) ∨
                (extra = 0 ∧ ReleaseEnd.run b ctx n left right z = .err code post))))

def execute (b : ReleaseRoute.Slots) (n count extra : Ptr) : SolanaM Unit := do
  let ctx ← ReleaseRoute.start b count
  let bal ← ReleaseRoute.pay b ctx n
  ReleaseEnd.collect b ctx
  if extra == 0 then ReleaseEnd.run b ctx n bal.1 bal.2 else SolanaM.require false 6028

theorem route :
    execute b n count extra = (ReleaseRoute.inspect b >>= fun _ => BankReleaseWire.run b n count extra) := by
  by_cases eq : extra = 0
  · subst extra
    rw [← BankReleaseRun.direct]
    simp only [execute,ReleaseRoute.execute,beq_self_eq_true,ite_true,ReleaseEnd.parts]
  · simp only [execute,ReleaseRoute.paid,ReleaseRoute.setup,ReleaseRoute.inspect,ReleaseEnd.collect,
      BankReleaseWire.run,Release.run,beq_iff_eq,ite_eq_right eq,GovernRole.assoc]

theorem stopped (fail : execute b n count extra s = .err code post) : Halt s post b n count extra code := by
  rw [execute] at fail
  cases start : ReleaseRoute.start b count s with
  | err c t =>
    rw [CollectSequence.refused start] at fail
    cases fail
    exact .inl start
  | ok ctx t =>
    rw [CollectSequence.bind start] at fail
    refine .inr ⟨ctx,t,start,?_⟩
    cases pay : ReleaseRoute.pay b ctx n t with
    | err c u =>
      rw [CollectSequence.refused pay] at fail
      cases fail
      exact .inl rfl
    | ok bal u =>
      obtain ⟨l,r⟩ := bal
      rw [CollectSequence.bind pay] at fail
      refine .inr ⟨l,r,u,rfl,?_⟩
      cases row : ReleaseEnd.collect b ctx u with
      | err c z =>
        rw [CollectSequence.refused row] at fail
        exact .inl fail
      | ok value z =>
        cases value
        rw [CollectSequence.bind row] at fail
        refine .inr ⟨z,rfl,?_⟩
        by_cases eq : extra = 0
        · subst extra
          exact .inr ⟨rfl,fail⟩
        · simp only [beq_iff_eq,ite_eq_right eq] at fail
          change SvmStep.err 6028 z = SvmStep.err code post at fail
          cases fail
          exact .inl ⟨eq,rfl,rfl⟩

end Program.BankReleaseHalt
