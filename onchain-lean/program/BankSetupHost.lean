import BankSetupReject

namespace Program.BankSetupHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankWire BankAuthority
variable {xs : List SerializedAccSpec} {ix : Bytes} {n : Ptr}
open BankSetupForm
variable {e : Env} {oracle : Key} {lookup : Derive}
    {o protocol d st sys : Raw} {out : List Raw × List Bytes}

theorem risk (sz : ix.length = len.toNat)
    (ok : Observation.dispatch e oracle lookup ix [o,protocol,d,m,st,a,sys] = some out) :
    Risk len ix := by
  simp [Observation.dispatch,Option.bind_eq_some_iff,guard,and_assoc] at ok
  have cond : ix.length = 10 ∧ ix.take 8 = ObserveRisk.tag := by
    unfold ObserveRisk.tag
    grind
  exact ⟨UInt64.toNat_inj.mp (sz.symm.trans cond.1),cond.2⟩

theorem funding
    (ok : Observation.dispatch e oracle lookup ix [o,protocol,d,m,st,a,f,x,sys] = some out) :
    Funding ix := by
  simp [Observation.dispatch,Observation.initFund,Option.bind_eq_some_iff,guard,and_assoc] at ok
  have bound : read ix 29 4 < 2^64 := by have := OwnerDelegate.readBound ix 29 4;omega
  refine ⟨UInt64.ofNat (read ix 29 4),?_,?_,?_,?_⟩
  · unfold ObserveTerms.tag
    grind
  · rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt bound]
    grind
  · rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt bound]
  · unfold ObserveTerms.fast
    grind

end Program.BankSetupHost
