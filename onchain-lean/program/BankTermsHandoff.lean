import BankTermsReceipt

namespace Program.BankTermsHandoff
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankSetupState ObserveFundBank BankWire BankAuthority
variable {n : Ptr} {ix : Bytes} {e : Env} {xs : List SerializedAccSpec} {z : Slots}
    {o protocol d st prev sys : Raw}
    (link : ObserveFundEntry.Linked s p xs z n e o protocol d m st a f prev sys ix)
    (ok : ObserveSetup.entry p s = .ok () t)
open BankSetupOutput BankSignedTerms
variable {ys : List SerializedAccSpec} {keys : Nat → Key} {env : Env} {lookup : Derive}
include link ok

theorem refresh (runtime : BankObservationRuntime.Runtime u q ys len env keys lookup)
    (count : ys.length = 6)
    (data : (row u q ys 4).data = BankWire.bytes t (AccountView.dataPtr z.f) 283) :
    BankObservationReceipt.Receipt u q ys len env keys lookup (Observe.entry q u) ∧
    Terms (message s p xs (33+4*n)) n (row (OwnerReceipt.visible u (Observe.entry q u)) q ys 4) := by
  have handoff : (row u q ys 4).data = (image t z.f f 283).data := by
    simp only [BankSetupOutput.image]
    exact data
  apply BankTermsReceipt.refresh _ runtime count
  exact BankTermsWriters.same (BankTermsOrigin.originated link ok) handoff

theorem funding (services : BankTermsReceipt.Services u q ys len env keys)
    (data : (row u q ys (BankTermsReceipt.index ys)).data =
      BankWire.bytes t (AccountView.dataPtr z.f) 283) :
    BankFunding.Receipt u q ys len env keys (Fund.entry q u) ∧
    Terms (message s p xs (33+4*n)) n
      (row (OwnerReceipt.visible u (Fund.entry q u)) q ys (BankTermsReceipt.index ys)) := by
  have handoff : (row u q ys (BankTermsReceipt.index ys)).data = (image t z.f f 283).data := by
    simp only [BankSetupOutput.image]
    exact data
  apply BankTermsReceipt.funding _ services
  exact BankTermsWriters.same (BankTermsOrigin.originated link ok) handoff

end Program.BankTermsHandoff
