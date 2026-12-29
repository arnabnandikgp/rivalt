import BankDepthMin

namespace Program.BankPremiumCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundDepth FundFields FundPremium BankGuarded
variable {ix : Bytes} {i : Ptr}

theorem run (h : FundFields.Read s ap fp i a f ix) (l : Layout s q i) :
    AtState s (Fund.premium ap fp i q) 6029 := by
  rw [parts]
  unfold staged
  iterate 5
    apply afterWord
  apply afterRead (show loadU16 fp 53 s = .ok (s.readU16 (fp+53)) s from rfl)
  apply afterWord
  apply afterGuard (FundSpec.check _ _ _ (FundFields.accepted h)) (gate _ _)
  intro t valid eq
  subst t
  apply afterRead (show stackAlloc 96 s = .ok (scratch s) (alloc s) from rfl)
  exact BankDepthMin.run (cells l) (quotes h) l.above valid (target h) (low h valid) (lots h) (deviation h)

theorem refused (h : FundFields.Read s ap fp i a f ix) (l : Layout s q i)
    (bad : premium (decodeDepth a f ix) = none) :
    ∃ t, Fund.premium ap fp i q s = .err 6029 t := by
  cases step : Fund.premium ap fp i q s with
  | ok v t =>
    cases v
    obtain ⟨_,ok,_⟩ := FundPremium.committed h l step
    rw [bad] at ok
    contradiction
  | err n t =>
    have eq := run h l _ _ step
    exact ⟨t,by rw [eq]⟩

end Program.BankPremiumCode
