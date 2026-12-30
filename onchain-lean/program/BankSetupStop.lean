import BankCreateStop

namespace Program.BankSetupStop
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankCreateStop CreateBank CreateSingle BankCreateAttempt
variable {e : Env} {o dst system : Raw} {g d sys pid : Ptr} {post : SvmState}
open ObserveFundRecord

def Failed (s : SvmState) (g mp d sys pid : Ptr) (e : Env) (o m dst system : Raw)
    (acc : Bool) (code : Ptr) (post : SvmState) :=
  Stop s (args s mp acc) g d sys pid (buf s) 2 (space acc)
    e o dst system (seeds m acc) code post

theorem fund {acc : Bool} (no : Failed s g mp d sys pid e o m dst system acc code post) :
    Observe.createFund g mp d sys pid acc s = .err code post := by
  rw [parts]
  rcases no with ⟨_,err|⟨ready,err⟩⟩ | ⟨_,_,b,z,w,ix,fee,a,_,err⟩
  · simp only [Bind.bind,SolanaM.bind,err]
  · simp only [Bind.bind,SolanaM.bind,ready,setupStep,err]
  · simp only [Bind.bind,SolanaM.bind,a.ready,setupStep,a.found,Pure.pure,SolanaM.pure,err]

theorem risk {z : ObserveRiskRoute.Slots} {cap : UInt16} {dom : Raw}
    (no : Stop s (ObserveRiskRoute.args z s) z.g z.dst z.sys z.pid (ObserveRiskRoute.buf s) 3 243
      e o dst system (ObserveRisk.seeds dom m) code post) :
    ObserveRiskRoute.issue z cap s = .err code post := by
  rw [ObserveRiskRoute.parts]
  rcases no with ⟨_,err|⟨ready,err⟩⟩ | ⟨_,_,b,w,r,ix,fee,a,_,err⟩
  · simp only [Bind.bind,SolanaM.bind,err]
  · simp only [Bind.bind,SolanaM.bind,ready,ObserveRiskRoute.setupStep,err]
  · simp only [Bind.bind,SolanaM.bind,a.ready,ObserveRiskRoute.setupStep,a.found,
      Pure.pure,SolanaM.pure,err]

end Program.BankSetupStop
