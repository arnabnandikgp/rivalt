import BankAdminBank

namespace Program.BankAlias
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

/-! The serializer supplies the key sequence independently of the
instruction's data. Only an original slot actually contains a key. -/
def Distinct (keys : Nat → Key) (count : Nat) :=
  ∀ i, i < count → ∀ j, j < i → keys j ≠ keys i

structure Canonical (xs : List SerializedAccSpec) (keys : Nat → Key) : Prop where
  repeated : ∀ i, i < xs.length →
    ((descriptor xs i).isDup = true ↔ ∃ j, j < i ∧ keys j = keys i)
  named : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    identity (descriptor xs i).key = keys i

variable {keys : Nat → Key} (canonical : Canonical xs keys)
include canonical

theorem distinct : Unique xs ↔ Distinct keys xs.length := by
  constructor
  · intro slots i hi j lt eq
    have dup := (canonical.repeated i hi).mpr ⟨j,lt,eq⟩
    rw [slots i hi] at dup
    contradiction
  · intro keys_ok i hi
    cases dup : (descriptor xs i).isDup
    · rfl
    obtain ⟨j,lt,eq⟩ := (canonical.repeated i hi).mp dup
    exact (keys_ok i hi j lt eq).elim

theorem alias (h : BankObserved.Input s p xs len)
    (idx : i < xs.length) (prev : j < i) (same : keys j = keys i) :
    ∃ code post, Govern.entry p s = .err code post ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (Govern.entry p s) = s :=
  BankOriginal.duplicate h idx ((canonical.repeated i idx).mpr ⟨j,prev,same⟩)

theorem named (ok : Unique xs) (idx : i < xs.length) :
    (row s p xs i).account.key = keys i := canonical.named i idx (ok i idx)

theorem decision (runtime : RuntimeInput s p xs len e) :
    GovernProof.Success (Govern.entry p s) ↔ Distinct keys xs.length ∧
      ∃ out, GovernContract.Contract e (GovernArgs.arguments (message s p xs len)) (records s p xs) out := by
  rw [BankAdminBank.decision runtime,← distinct canonical]
  exact ⟨fun ⟨z,orig,rule⟩ => ⟨orig,z,rule⟩,fun ⟨orig,z,rule⟩ => ⟨z,orig,rule⟩⟩

end Program.BankAlias
