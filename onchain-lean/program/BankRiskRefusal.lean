import BankRiskPrefix

namespace Program.BankRiskRefusal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateBank CreateSingle BankCreateAttempt BankCreateStop ObserveRisk ObserveRiskRoute
variable {xs : List SerializedAccSpec} {e : Env} {o protocol d st sys : Raw}
    {z : Slots} {limit : UInt16} {post : SvmState}
    (link : ObserveRiskEntry.Linked s p xs z e o protocol d m st a sys limit)
open BankRiskPrefix

def Refusal (s : SvmState) (z : Slots) (e : Env) (o protocol d m st a sys : Raw)
    (limit : UInt16) (code : Ptr) (post : SvmState) :=
  (¬ ObserveAccess.Authorized e o protocol d m st ∧ auth z s = .err code post) ∨
  (ObserveAccess.Authorized e o protocol d m st ∧ ∃ t, auth z s = .ok () t ∧
    ((¬ (Addressed e o a sys (seeds d m) ∧ cost s 243 ≤ funds s z.g) ∧
      Stop t (args z t) z.g z.dst z.sys z.pid (buf t) 3 243 e o a sys (seeds d m) code post) ∨
    (Addressed e o a sys (seeds d m) ∧ cost s 243 ≤ funds s z.g ∧ ¬ eligible e m st limit ∧
      ∃ b u, opened t u z b ∧
      Allocated u z.g z.dst z.pid 243 o.account.key e.runtime.clearing (funds s z.g) (cost s 243) ∧
      finish z limit b u = .err code post)))

include link in
theorem refused (err : ObserveSetup.entry p s = .err code post) :
    Refusal s z e o protocol d m st a sys limit code post ∧
      OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  refine ⟨?_,by rw [err];rfl⟩
  have rule := (ObserveAccess.authorized link.admin 6004).iff
  cases authStep : auth z s with
  | err c v =>
    rw [route link.serialized link.wide link.count limit link.bytes,link.eq,execute] at err
    simp only [Bind.bind,SolanaM.bind,authStep] at err
    cases err
    left
    refine ⟨?_,authStep⟩
    intro yes
    obtain ⟨_,ok⟩ := rule.mpr yes
    unfold auth at authStep
    rw [authStep] at ok
    contradiction
  | ok r t =>
    cases r
    refine .inr ⟨rule.mp ⟨t,authStep⟩,t,authStep,?_⟩
    by_cases yes : Addressed e o a sys (seeds d m) ∧ cost s 243 ≤ funds s z.g
    · obtain ⟨b,u,op⟩ := (permitted link authStep).mpr yes
      obtain ⟨step,alloc⟩ := openedCall link authStep op
      rw [step] at err
      refine .inr ⟨yes.1,yes.2,?_,b,u,op,alloc,err⟩
      intro good
      obtain ⟨ms,ss⟩ := ObserveRiskEntry.sizes link authStep
      obtain ⟨_,ok,_⟩ := (ObserveRiskFinish.finished
        (link.reads t b u authStep op) ms ss alloc.zero limit b).2 good
      rw [err] at ok
      contradiction
    · have no := mt (permitted link authStep).mp yes
      have map := link.mapping t authStep
      obtain ⟨_,_,stop⟩ := stopped map (mt (BankCreateReturn.accepted map).mpr no)
      rw [authorized link authStep,BankSetupStop.risk stop] at err
      cases err
      exact .inl ⟨yes,stop⟩

end Program.BankRiskRefusal
