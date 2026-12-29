import BankObservationRuntime

namespace Program.BankObservationComplete
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}
open BankObservationInputs BankObservationFeed BankOriginal
open BankObservationRequired BankObservationDecision
open BankObservationBank BankObservationRoute
open BankObservationRuntime

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (lookup : Derive) :=
  8 ≤ len ∧ Selected xs (message s p xs len) ∧ BankAlias.Distinct keys xs.length ∧
    Rule s p xs e lookup

variable (h : Runtime s p xs len e keys lookup) (route : Route xs)
include h route

theorem accepted (ok : Observe.entry p s = .ok () t) :
    Request s p xs len e keys lookup ∧ BankRefreshPost.Result s t p xs len e lookup := by
  have form : 8 ≤ len ∧ Selected xs (message s p xs len) := by
    apply Classical.byContradiction
    intro no
    rw [malformed h.serialized route no] at ok
    contradiction
  obtain ⟨wide,sel⟩ := form
  have n : xs.length = 5 ∨ xs.length = 6 := sel.imp And.left And.left
  have b := required h.serialized (by have := h.room;omega) sel ok
  have disjoint := (BankAlias.distinct h.canonical).mp (BankObservationRequired.distinct n b)
  have linked := links h sel b
  exact ⟨⟨wide,sel,disjoint,(decision linked).mp ⟨_,ok⟩⟩,committed linked ok⟩

theorem iff_request : (∃ t, Observe.entry p s = .ok () t) ↔ Request s p xs len e keys lookup := by
  constructor
  · exact fun ⟨_,ok⟩ => (accepted h route ok).1
  · rintro ⟨_,sel,dist,rule⟩
    have orig := (BankAlias.distinct h.canonical).mpr dist
    have n : xs.length = 5 ∨ xs.length = 6 := sel.imp And.left And.left
    have body := BankObservationBody.body h.id orig n rule
    exact (decision (links h sel body)).mpr rule

theorem rollback (no : ¬ Request s p xs len e keys lookup) :
    ∃ code post, Observe.entry p s = .err code post ∧ OwnerReceipt.visible s (Observe.entry p s) = s :=
  BankShape.rollback (fun ok => no ((iff_request h route).mp ok))

theorem duplicate (a : i < j) (b : j < xs.length) (same : keys i = keys j) :
    ∃ code post, Observe.entry p s = .err code post ∧ OwnerReceipt.visible s (Observe.entry p s) = s :=
  rollback h route (fun req => req.2.2.1 j b i a same)

end Program.BankObservationComplete
