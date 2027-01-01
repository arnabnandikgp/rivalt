import CrossDeficitReplay

namespace Program.CrossDeficitRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitWire (slots)
open CrossDeficitAdmission (audit)
open CrossDeficitValidate (suffix)
open CrossDeficitBegin (Initial)
open CrossDeficitPlan (Track attempt output rewrite)
open CrossDeficitDecision (approved trace)
open CrossDeficitWritten (Written)
open CrossDeficitAttest (Matches)
open BankWire (message)
open GovernInput (Frame)
open GovernProof (Success)
variable {s t : SvmState} {p len : Ptr} {ds : List SerializedAccSpec} {a : Track}
    {all out : List Row} {events : List Bytes}

open CrossDeficitPlan (step sequence scan first next fresh revision session)
open CrossDeficitBank (Bank)
open CrossDeficitScope (growth preserved covered restricted newOnly heldRevision honest)

open CrossDeficitReplay (Counters updated countAfter once)
open CrossDeficitEligibility (Current)
open CrossDeficitPlan (changed)
open CrossDeficitScan (discount)

/-- Branch-independent bounds, precise affected markets and postimages. The
ordering guarantee alone needs an already sorted input session. -/
structure Recorded (rt : Runtime) (slot : UInt64) (ix : Bytes) (b : Bundle)
    (rest : List Row) (xs : List Item) (a : Track) : Prop where
  expected : guardStep b ix
  positions : xs.length = count b ∧ ∀ i, ∀ hi : i < xs.length, Current rt slot b rest i xs[i]
  ordered : (xs.map mid).Pairwise (· < ·)
  funded : reserved b = (word b.ma.raw 91).toNat ∧ word b.ma.raw 91 ≤ word b.ma.raw 83
  deficit : equity b xs < 0
  reports : (surplus b xs).natAbs < 2^127 ∧ (surplus b xs - a.withheld*10000).natAbs < 2^127
  shortfall : ∀ x ∈ xs, debt x ≤ 2*10^32 ∧ debt x < 2^127
  withheld : a.withheld = (xs.map (discount (first b))).sum
  additions : ∀ x, x ∈ a.additions ↔ x ∈ xs ∧ 0 < debt x ∧ mid x ∉ held b
  restricted : ∀ x ∈ xs, claim x < 0 → mid x ∈ a.markets
  affected : ∀ i, i ∈ a.markets ↔ i ∈ held b ∨ ∃ x ∈ xs, i = mid x ∧ 0 < debt x
  sorted : (held b).Pairwise (· < ·) → a.markets.Pairwise (· < ·)
  size : a.markets.length ≤ 16 ∧ a.markets.length = prior b + a.additions.length ∧
    0 < a.additions.length ∧ (trace b xs a).length = a.additions.length + 1
  eligible : ∀ x ∈ a.additions, x.risk.raw.account.writable = true ∧ CrossDeficitChange.room x.risk.raw
  gated : ∀ x ∈ a.additions, (rewrite a x.risk).raw.data = changed x.risk.raw
  localized : ∀ r, rewrite a r ≠ r →
    ∃ x ∈ xs, x.risk.raw.account.key = r.raw.account.key ∧ 0 < debt x ∧ mid x ∉ held b
  unchanged : (rows (output b a) (rest.map (rewrite a))).map (·.funds) = (rows b rest).map (·.funds) ∧
    (rows (output b a) (rest.map (rewrite a))).map (·.raw.account) = (rows b rest).map (·.raw.account)
  revision : Counters b a
  stale : ∀ rt' slot' tail, (attempt rt' slot' ix (rows (output b a) tail)).1 = none

theorem recorded (ok : approved rt slot ix b rest xs a) : Recorded rt slot ix b rest xs a := by
  obtain ⟨pre,_,yes⟩ := ok.1
  obtain ⟨_,_,_,_,_,expected,_,res⟩ := pre
  refine ⟨expected,CrossDeficitEligibility.currentRows ok.1,yes.2.2.1,⟨res,yes.2.1⟩,
    (honest ok).1,(honest ok).2,(CrossDeficitScan.checked ok.2.1 (by simp [first])).1,
    (CrossDeficitScope.newKeys ok).2,fun _ => newOnly ok,fun _ => restricted ok,
    covered ok,fun sorted => (growth ok sorted).1,countAfter ok,fun _ => heldRevision ok,?_,
    fun _ => CrossDeficitScope.changedOnly ok,preserved a b rest,updated ok,once ok⟩
  intro x member
  have hit : a.additions.any (fun y => y.risk.raw.account.key == x.risk.raw.account.key) = true :=
    List.any_eq_true.mpr ⟨x,member,beq_iff_eq.mpr rfl⟩
  rw [rewrite,ite_eq_left hit]

theorem receipt (h : Bank s p len ds rt all) (op : CrossDeficit.entry p s = .ok () t) :
    let q := slots p ds len
    let msg := message s p ds len
    ∃ b rest xs a, all = rows b rest ∧
      attempt rt s.slot msg all = (some (rows (output b a) (rest.map (rewrite a))),trace b xs a) ∧
      approved rt s.slot msg b rest xs a ∧
      Written s t p ds (dataPtr q.margin) q.session b rest xs a ∧
      Recorded rt s.slot msg b rest xs a := by
  obtain ⟨b,rest,xs,a,eq,valid,expected,writes⟩ := CrossDeficitSigned.applied h op
  exact ⟨b,rest,xs,a,eq,expected,valid,writes,recorded valid⟩

end Program.CrossDeficitRights
