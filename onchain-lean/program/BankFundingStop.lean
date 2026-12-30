import BankFundingPrefix

namespace Program.BankFundingStop
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open CreateBank CreateSingle BankCreateAttempt BankCreateStop ObserveFundBank ObserveFundRoute
variable {xs : List SerializedAccSpec} {e : Env} {o protocol d st sys : Raw}
    {z : Slots} {n : Ptr} {ix : Bytes} {post : SvmState}
    (link : ObserveFundEntry.Linked s p xs z n e o protocol d m st a f x sys ix)
open BankFundingPrefix BankSetupStop ObserveFundRecord
variable (ok : auth z s = .ok () t)
include link ok

theorem stopFirst (no : ¬ Charge s z e o m f sys false) :
    ∃ code post, Failed t z.g z.m z.f z.sys z.pid e o m f sys false code post ∧
      ObserveSetup.entry p s = .err code post := by
  have ctx := (link.bank t ok).first
  have bad := mt (first link ok).mp no
  have denied := mt (openRecord ctx).mpr bad
  obtain ⟨code,post,stop⟩ := stopped ctx.mapping denied
  have fail : ObserveFundBank.fund z t = .err code post := BankSetupStop.fund stop
  refine ⟨code,post,stop,?_⟩
  rw [ObserveFundRoute.route link.serialized link.wide link.count link.form link.bytes,link.eq,execute]
  simp only [Bind.bind,SolanaM.bind,ok,fail]

theorem stopSecond (one : ObserveFundBank.fund z t = .ok () u) (no : ¬ Charge s z e o m x sys true) :
    ∃ code post, Failed u z.g z.m z.acc z.sys z.pid e o m x sys true code post ∧
      ObserveSetup.entry p s = .err code post := by
  have ctx := (link.bank t ok).second u one
  have bad := mt (second link ok one).mp no
  have denied := mt (openRecord ctx).mpr bad
  obtain ⟨code,post,stop⟩ := stopped ctx.mapping denied
  have fail : accumulator z u = .err code post := BankSetupStop.fund stop
  refine ⟨code,post,stop,?_⟩
  rw [ObserveFundRoute.route link.serialized link.wide link.count link.form link.bytes,link.eq,execute]
  simp only [Bind.bind,SolanaM.bind,ok,one,fail]

theorem both (bank : Both t u z) :
    ObserveSetup.entry p s = (ObserveFundRoute.risk z >>= fun _ => ObserveFundFinish.issue z n) u := by
  obtain ⟨v,one,two⟩ := bank
  rw [ObserveFundRoute.route link.serialized link.wide link.count link.form link.bytes,link.eq,execute]
  simp only [Bind.bind,SolanaM.bind,ok,one,two]

end Program.BankFundingStop
