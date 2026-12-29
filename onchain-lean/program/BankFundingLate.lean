import BankFundingStop

namespace Program.BankFundingLate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateBank CreateSingle BankCreateAttempt BankCreateStop ObserveFundBank ObserveFundRoute
variable {xs : List SerializedAccSpec} {e : Env} {o protocol d st sys : Raw}
    {z : Slots} {n : Ptr} {ix : Bytes} {post : SvmState}
    (link : ObserveFundEntry.Linked s p xs z n e o protocol d m st a f x sys ix)
open BankFundingPrefix BankFundingStop

def Late (u : SvmState) (z : Slots) (n : Ptr) (e : Env) (d m st a : Raw)
    (ix : Bytes) (code : Ptr) (post : SvmState) :=
  (¬ (Governance.risk e d m a ∧ a.account.writable = true) ∧ risk z u = .err code post) ∨
  ((Governance.risk e d m a ∧ a.account.writable = true) ∧ ¬ ObserveTerms.eligible e st a ix n ∧
    ∃ v, risk z u = .ok () v ∧ ObserveFundFinish.issue z n v = .err code post)

include link in
theorem afterBoth (ok : auth z s = .ok () t) (bank : Both t u z)
    (err : ObserveSetup.entry p s = .err code post) :
    (∃ b k, Paid t u z e o m f x sys b k) ∧ Late u z n e d m st a ix code post := by
  obtain ⟨b,l,paid⟩ := ObserveFundBank.paid (link.bank t ok) bank
  refine ⟨⟨b,l,paid⟩,?_⟩
  rw [both link ok bank] at err
  have snap := link.risk t u ok bank
  have rule := ObserveAccess.snapshot snap
  cases test : risk z u with
  | err rc w =>
    simp only [Bind.bind,SolanaM.bind,test] at err
    cases err
    refine .inl ⟨?_,test⟩
    intro yes
    obtain ⟨_,check⟩ := rule.iff.mpr yes
    unfold ObserveFundRoute.risk at test
    rw [test] at check
    contradiction
  | ok r v =>
    cases r
    simp only [Bind.bind,SolanaM.bind,test] at err
    refine .inr ⟨rule.iff.mp ⟨v,test⟩,?_,v,test,err⟩
    intro good
    have complete := ObserveFundFinish.complete (link.inputs t u ok bank)
      (rule.frame v test) snap.account snap.len paid.terms paid.state
    obtain ⟨_,last,_⟩ := complete.2 good
    rw [err] at last
    contradiction

end Program.BankFundingLate
