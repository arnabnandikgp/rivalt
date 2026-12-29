import BankAlias

namespace Program.BankSequence
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents
open BankBody BankAdminCount
open BankOriginal BankAuthority
open GovernCheck Governance
open BankServices
open BankAdminBank

/-! Status, configuration and maintenance all consume the signed
market-state revision. The independent contract identifies the word. -/
theorem expected {out : GovernContract.Result} (many : 5 ≤ xs.length)
    (rule : Rule s p xs len e out) :
    word (row s p xs 4) 42 = OwnerMove.amount (message s p xs len) := by
  unfold OwnerMove.amount
  rw [← GovernArgs.firstWord]
  have form := BankAdminForm.contract (len := len) (length ..) rule.2
  rw [BankTable.count] at form
  have contract := rule.2
  by_cases five : xs.length = 5
  · rw [BankGovern.five five] at contract
    rcases contract.2.2 with status|config
    · exact status.2.2.1
    · exact config.2.2.1
  have six : xs.length = 6 := by
    rcases form with ⟨n,_⟩|⟨n,_⟩|⟨n,_⟩|⟨n,_⟩ <;> omega
  rw [BankGovern.six six] at contract
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,rev,_⟩ := contract
  exact rev

variable (runtime : RuntimeInput s p xs len e) (many : 5 ≤ xs.length)
    (ok : Govern.entry p s = .ok () t)
include runtime many ok

theorem advances :
    word (row s p xs 4) 42 = OwnerMove.amount (message s p xs len) ∧
    (word (row t p xs 4) 42).toNat = (word (row s p xs 4) 42).toNat+1 := by
  obtain ⟨_,rule⟩ := (BankAdminBank.decision runtime).mp ⟨_,ok⟩
  have before := expected many rule
  have shape := BankAdminBody.required runtime.serialized ok
  have input := BankAdminInput.input runtime shape
  refine ⟨before,?_⟩
  by_cases five : xs.length = 5
  · exact (BankMarketRead.readback five (BankAdminResult.complete input) ok).2.1
  have form := BankAdminResult.selected input ok
  rcases form with ⟨n,_⟩ | ⟨n,_⟩ | ⟨n,_⟩ | ⟨n,wide,tag⟩
  · omega
  · contradiction
  · contradiction
  rw [before]
  simpa only [OwnerMove.amount,GovernArgs.firstWord] using (BankRevision.counters (input.risk n wide tag) ok).1

theorem invalidates : word (row s p xs 4) 42 ≠ word (row t p xs 4) 42 := by
  have next := (advances runtime many ok).2
  intro eq
  rw [eq] at next
  omega

end Program.BankSequence
