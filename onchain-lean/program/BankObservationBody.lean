import BankObservationRequired

namespace Program.BankObservationBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal
open BankObservationRequired BankObservationDecision

variable (recv : BankWire.program s p xs len = e.runtime.clearing) (orig : Unique xs)
include recv orig

theorem records (count : 4 ≤ xs.length)
    (auth : ObserveAccess.Readable e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) profile) :
    Records xs (receiver s p xs len) := by
  obtain ⟨domain,⟨market,state⟩,⟨snap,_⟩,_⟩ := auth
  simp only [Governance.domain,Governance.market,Governance.state,Governance.risk,
    Bool.and_eq_true,GovernContract.record_iff,and_assoc] at domain market state snap
  exact ⟨BankContractBody.field recv orig (by omega) domain,
    BankContractBody.field recv orig (by omega) market.1,BankContractBody.field recv orig (by omega) state.1,
    BankContractBody.field recv orig (by omega) snap.1⟩

theorem body (count : xs.length = 5 ∨ xs.length = 6) (r : Rule s p xs e lookup) :
    Body xs (receiver s p xs len) := by
  obtain ⟨inputs,terms⟩ := r
  have last : Feed xs (xs.length-1) :=
    ⟨orig _ (by omega),BankTable.size.symm.trans terms.1.1.2.2.2.2.1⟩
  split at inputs
  · exact ⟨records recv orig (by omega) inputs,last,fun _ => by omega⟩
  obtain ⟨read,fund,_⟩ := inputs
  simp only [Observation.funding,Bool.and_eq_true,GovernContract.record_iff,and_assoc] at fund
  exact ⟨records recv orig (by omega) read,last,fun _ => BankContractBody.field recv orig (by omega) fund.1⟩

end Program.BankObservationBody
