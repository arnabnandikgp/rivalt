import BankSequence

namespace Program.BankObsolete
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

open BankSequence

theorem mismatched (runtime : RuntimeInput s p xs len e) (many : 5 ≤ xs.length)
    (old : OwnerMove.amount (message s p xs len) ≠ word (row s p xs 4) 42) :
    ∃ code post, Govern.entry p s = .err code post ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (Govern.entry p s) = s := by
  have no : ¬ GovernProof.Success (Govern.entry p s) := by
    intro yes
    obtain ⟨_,rule⟩ := (BankAdminBank.decision runtime).mp yes
    exact old (expected many rule).symm
  obtain ⟨code,post,err,rollback⟩ := BankShape.rollback (s := s) no
  exact ⟨code,post,err,(BankAdminTrace.refused runtime.serialized.wire err).1,rollback⟩

variable (runtime : RuntimeInput s p xs len e) (many : 5 ≤ xs.length)
    (ok : Govern.entry p s = .ok () t)
include runtime many ok

/-! The second request can change selector, terms, signer or placement.
Only the revision and the current value read back from state are linked. -/
theorem competing {ys : List SerializedAccSpec} {size : Ptr} {env : Env}
    (second : RuntimeInput u q ys size env) (edit : 5 ≤ ys.length)
    (same : OwnerMove.amount (message u q ys size) = OwnerMove.amount (message s p xs len))
    (now : word (row u q ys 4) 42 = word (row t p xs 4) 42) :
    ∃ code post, Govern.entry q u = .err code post ∧ traceOf post = traceOf u ∧
      OwnerReceipt.visible u (Govern.entry q u) = u := by
  apply mismatched second edit
  rw [same,now,← (advances runtime many ok).1]
  exact invalidates runtime many ok

theorem funding (env : Env) (r b a f x : Raw) (report : Bytes)
    (prior : word a 169 = word (row s p xs 4) 42) :
    FundingWire.dispatch env report [r,row t p xs 2,row t p xs 3,row t p xs 4,b,a,f,x] = none :=
  RoleUse.stale (by rw [prior];exact invalidates runtime many ok) _ _ _ _ _ _ _

theorem portfolio {r : CashAccounts.Runtime} {now : RiskWire.Clock} {dom : Key} {as : List Raw}
    {keys : RiskWire.Keys} {mid : UInt32} {leg : Rivalt.Risk.Leg} {a : Raw}
    (stateFound : ∀ v ∈ as, v.account.key = keys.state → v = row t p xs 4)
    (riskFound : ∀ v ∈ as, v.account.key = keys.risk → v = a)
    (prior : word a 169 = word (row s p xs 4) 42) :
    RiskWire.load r now dom as keys mid leg = none :=
  staleRefused stateFound riskFound (by rw [prior];exact invalidates runtime many ok)

end Program.BankObsolete
