import BankFundReads

namespace Program.BankFinalBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundFinalAdmission FundFinalRoute
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {out : FundingWire.Final} {r : Raw}
open BankFinalize
open BankFinalizeResult
variable {a f x m : Raw} {c : RiskWire.Clock} {requested : Nat}
open GovernInput GovernLookup BankObserved BankOriginal
variable {d mp ap fp xp pid : Ptr}
open OwnerScratch GovernCheck BankFinalForm

structure Body (xs : List SerializedAccSpec) (id : Pubkey) : Prop where
  domain : Field xs 0 82 id
  market : Field xs 1 83 id
  risk : Field xs 2 243 id
  funding : Field xs 3 283 id
  accumulator : Field xs 4 150 id

theorem distinct {id : Pubkey} (n : xs.length = 5) (body : Body xs id) : Unique xs := by
  intro i idx
  have cases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 := by omega
  rcases cases with rfl|rfl|rfl|rfl|rfl
  · exact body.domain.original
  · exact body.market.original
  · exact body.risk.original
  · exact body.funding.original
  · exact body.accumulator.original

theorem required (h : BankObserved.Input s p xs len) (space : 288 ≤ s.stackSp.toNat)
    (n : xs.length = 5) (ok : FundFinalAdmission.admit (slots p xs len) s = .ok () t) :
    Body xs (receiver s p xs len) := by
  simp only [FundFinalAdmission.admit,marketOp,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at ok
  obtain ⟨u,dom,v,⟨_,mk,_,eq⟩,w,snap,_,last,_⟩ := ok
  subst v
  obtain ⟨dc,f⟩ := BankObservationInputs.domain (by omega) dom
  obtain ⟨mc,g⟩ := BankFundReads.market (by have := f.level;omega) mk
  have second := compose f g
  obtain ⟨ac,k⟩ := BankFundReads.snapshot (by have := second.level;omega) snap
  have third := compose second k
  obtain ⟨fc,xc⟩ := BankFundReads.accounts last
  exact ⟨BankDescriptor.passed h (by omega) (initial s) dc,
    BankDescriptor.passed h (by omega) f mc,BankDescriptor.passed h (by omega) second ac,
    BankDescriptor.passed h (by omega) third fc,BankDescriptor.passed h (by omega) third xc⟩

theorem allowed (id : BankWire.program s p xs len = e.runtime.clearing)
    (orig : Unique xs) (count : xs.length = 5) (ok : Allowed e (rows s p xs)) :
    Body xs (receiver s p xs len) := by
  obtain ⟨dom,mk,⟨snap,_⟩,⟨cfg,acc,_⟩,_⟩ := ok
  simp only [BankFinalize.rows,Governance.domain,Governance.market,Governance.risk,Observation.funding,
    Bool.and_eq_true,GovernContract.record_iff,and_assoc] at dom mk snap cfg acc
  exact ⟨BankContractBody.field id orig (by omega) dom,BankContractBody.field id orig (by omega) mk.1,
    BankContractBody.field id orig (by omega) snap.1,BankContractBody.field id orig (by omega) cfg.1,
    BankContractBody.field id orig (by omega) acc⟩

end Program.BankFinalBody
