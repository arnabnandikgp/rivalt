import BankObservationBank

namespace Program.BankObservationDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObservation
open BankObservationReader
open BankObservationSource
open BankObservationBank

/-! The profile is determined by the selected instruction. The funding
record is consumed only for the funded refresh. -/
def Rule (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) (lookup : Derive) :=
  let m := row s p xs 1
  let a := row s p xs 3
  let b := row s p xs 4
  let st := row s p xs 2
  let d := row s p xs 0
  (if xs.length = 5 then ObserveAccess.Readable e d m st a 1
    else ObserveAccess.Readable e d m st a 2 ∧
      (Observation.funding e m b ∧ b.account.writable = true)) ∧
    BankRefresh.Rule e lookup m st a (row s p xs (xs.length-1))

variable (h : Plain s p xs len e lookup ∨ Funded s p xs len e lookup)
include h

theorem decision : (∃ t, Observe.entry p s = .ok () t) ↔ Rule s p xs e lookup := by
  change GovernProof.Success _ ↔ _
  rcases h with a|a
  · rw [BankRefresh.plain (plain a)]
    simp only [Rule,a.count,ite_true]
  · rw [BankRefresh.funded (funded a)]
    simp only [Rule,a.count,show ¬ (6:Nat) = 5 by decide,ite_false,and_assoc]

theorem refused (no : ¬ Rule s p xs e lookup) :
    ∃ code post, Observe.entry p s = .err code post ∧ OwnerReceipt.visible s (Observe.entry p s) = s :=
  BankShape.rollback (fun ok => no ((decision h).mp ok))

theorem receipt : (∃ t, Observe.entry p s = .ok () t ∧ BankRefreshPost.Result s t p xs len e lookup)
    ↔ Rule s p xs e lookup := by
  rw [← decision h]
  exact ⟨fun ⟨_,ok,_⟩ => ⟨_,ok⟩,fun ⟨_,ok⟩ => ⟨_,ok,committed h ok⟩⟩

end Program.BankObservationDecision
