import CrossDeficitEligibility
import CrossDeficitChange

namespace Program.CrossDeficitScope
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

open CrossDeficitDecision (approved trace)
open CrossDeficitPlan (Track first gate output rewrite attempt changed)
open CrossDeficitScan (owing discount)
variable {a : Track} {r : Row}

theorem priorCount (b : Bundle) : (held b).length = prior b := by simp [held]

theorem newKeys (ok : approved rt slot ix b rest xs a) :
    a.additions = xs.filter (owing (first b)) ∧
    a.withheld = (xs.map (discount (first b))).sum := by
  obtain ⟨new,discount⟩ := CrossDeficitScan.exact ok.2.1 ok.1.2.2.2.2.1
  simpa only [first,List.nil_append,Int.zero_add] using And.intro new discount

theorem newOnly (ok : approved rt slot ix b rest xs a) :
    x ∈ a.additions ↔ x ∈ xs ∧ 0 < debt x ∧ mid x ∉ held b := by
  rw [(newKeys ok).1,List.mem_filter,owing,decide_eq_true_eq]
  rfl

theorem covered (ok : approved rt slot ix b rest xs a) (i : Nat) :
    i ∈ a.markets ↔ i ∈ held b ∨ ∃ x ∈ xs, i = mid x ∧ 0 < debt x :=
  CrossDeficitHolds.extension ok.2.1

theorem restricted (ok : approved rt slot ix b rest xs a) (member : x ∈ xs)
    (negative : claim x < 0) : mid x ∈ a.markets :=
  (covered ok _).mpr (.inr ⟨x,member,rfl,CrossDeficitScan.debtor negative⟩)

theorem changedOnly (ok : approved rt slot ix b rest xs a) (diff : rewrite a r ≠ r) :
    ∃ x ∈ xs, x.risk.raw.account.key = r.raw.account.key ∧ 0 < debt x ∧ mid x ∉ held b := by
  rw [rewrite] at diff
  split at diff
  · rename_i hit
    obtain ⟨x,inside,key⟩ := List.any_eq_true.mp hit
    obtain ⟨member,debt,fresh⟩ := (newOnly ok).mp inside
    exact ⟨x,member,beq_iff_eq.mp key,debt,fresh⟩
  · contradiction

theorem noTransfer (r : Row) (a : Track) :
    (rewrite a r).funds = r.funds ∧ (rewrite a r).raw.account = r.raw.account ∧
    (rewrite a r).raw.signer = r.raw.signer ∧ (rewrite a r).raw.executable = r.raw.executable := by
  rw [rewrite]
  split <;> exact ⟨rfl,rfl,rfl,rfl⟩

theorem preserved (a : Track) (b : Bundle) (rest : List Row) :
    (rows (output b a) (rest.map (rewrite a))).map (·.funds) = (rows b rest).map (·.funds) ∧
    (rows (output b a) (rest.map (rewrite a))).map (·.raw.account) = (rows b rest).map (·.raw.account) := by
  have funds : (rest.map (rewrite a)).map (·.funds) = rest.map (·.funds) := by
    rw [List.map_map]
    exact List.map_congr_left (fun r _ => (noTransfer r a).1)
  have keys : (rest.map (rewrite a)).map (·.raw.account) = rest.map (·.raw.account) := by
    rw [List.map_map]
    exact List.map_congr_left (fun r _ => (noTransfer r a).2.1)
  simp only [rows,output,List.map_cons,funds,keys,and_self]

theorem growth (ok : approved rt slot ix b rest xs a)
    (order : (held b).Pairwise (· < ·)) :
    a.markets.Pairwise (· < ·) ∧ a.markets.length ≤ 16 ∧
    a.markets.length = prior b + a.additions.length ∧ 0 < a.additions.length ∧
    (trace b xs a).length = a.additions.length+1 := by
  have room := ok.1.2.2.2.2.2.2
  obtain ⟨sorted,cap,eq⟩ := CrossDeficitHolds.bounds ok.2.1 order (by
    rw [first,priorCount];exact room)
  have increased := ok.2.2.1.1
  simp only [first,List.length_nil,Nat.add_zero,priorCount] at eq
  exact ⟨sorted,cap,eq,by omega,by simp [trace]⟩

theorem heldRevision (ok : approved rt slot ix b rest xs a)
    (add : x ∈ a.additions) :
    x.risk.raw.account.writable = true ∧ CrossDeficitChange.room x.risk.raw :=
  (CrossDeficitScan.checked ok.2.1 (by simp [first])).2 x add

theorem honest (ok : approved rt slot ix b rest xs a) :
    equity b xs < 0 ∧ (surplus b xs).natAbs < 2^127 ∧
      (surplus b xs - a.withheld*10000).natAbs < 2^127 :=
  ⟨ok.1.2.2.2.2.2.1,(CrossDeficitEligibility.arithmetic ok).2⟩

end Program.CrossDeficitScope
