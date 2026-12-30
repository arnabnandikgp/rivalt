import BankActiveRequired

namespace Program.BankActiveBody
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}
open BankActiveFront BankActiveChecks
open BankActiveRequired BankOriginal
variable {id : Pubkey}

theorem original (n : xs.length = 14) (body : Body xs id) : Unique xs := by
  intro i hi
  by_cases lo : 10 ≤ i
  · exact (body.counters i lo (by omega)).original
  have few : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨
      i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 := by omega
  rcases few with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact body.admin.parents.first
  · exact body.admin.parents.config.original
  · exact body.admin.parents.domain.original
  · exact body.admin.markets.market.original
  · exact body.admin.markets.state.original
  · exact body.admin.risk.original
  · exact body.reserves.insurance.original
  · exact body.reserves.fees.original
  · exact body.reserves.budget.original
  · exact body.reserves.layout.original

variable (recv : BankWire.program s p xs len = e.runtime.clearing) (orig : Unique xs)
    (count : xs.length = 14)
include recv orig count

theorem admin (auth : ActivateAdmission.Authorized e (rows s p xs)) :
    Admin xs (receiver s p xs len) := by
  obtain ⟨⟨root,market,state⟩,_,snap,_⟩ := auth
  simp only [Governance.market,Governance.state,Governance.risk,Bool.and_eq_true,
    GovernContract.record_iff,and_assoc] at market state snap
  exact ⟨BankContractBody.parents recv orig (by omega) root,
    ⟨BankContractBody.field recv orig (by omega) market.1,BankContractBody.field recv orig (by omega) state.1⟩,
    BankContractBody.field recv orig (by omega) snap.1⟩

theorem reserves (valid : Activation.reserves e (row s p xs 2) (row s p xs 3) (row s p xs 6)
    (row s p xs 7) (row s p xs 8) (row s p xs 9)) :
    Reserves xs (receiver s p xs len) := by
  simp only [Activation.reserves,Registry.layoutOK,Bool.and_eq_true,GovernContract.record_iff,
    and_assoc] at valid
  obtain ⟨ins,_,_,fee,_,_,budget,_,_,_,layout,_⟩ := valid
  exact ⟨BankContractBody.field recv orig (by omega) ins,BankContractBody.field recv orig (by omega) fee,
    BankContractBody.field recv orig (by omega) budget,BankContractBody.field recv orig (by omega) layout⟩

theorem shards (valid : Activation.counters e (row s p xs 3)
    [row s p xs 10,row s p xs 11,row s p xs 12,row s p xs 13]) (lo : 10 ≤ i) (hi : i < 14) :
    Field xs i 59 (receiver s p xs len) := by
  have good := ActivateShards.allGood valid (row s p xs i) (by
    have : i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 := by omega
    rcases this with rfl|rfl|rfl|rfl <;> simp)
  have ok := good.2
  simp only [Activation.counter,Bool.and_eq_true,GovernContract.record_iff,and_assoc] at ok
  exact BankContractBody.field recv orig (by omega) ok.1

theorem body (rule : BankActivate.Rule e (rows s p xs) (message s p xs len)) :
    Body xs (receiver s p xs len) :=
  ⟨admin recv orig count rule.1.1,reserves recv orig count rule.1.2.1,
    fun _ => shards recv orig count rule.1.2.2⟩

end Program.BankActiveBody
