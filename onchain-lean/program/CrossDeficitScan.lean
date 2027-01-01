import CrossDeficitHolds

namespace Program.CrossDeficitScan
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
open CrossDeficitPlan (Track fresh next scan changeable)
variable {a z : Track}

theorem claimSplit (x : Item) :
    claim x = trading x + Portfolio.pending x.leg + max (x.leg.leg.q*x.leg.price-x.leg.leg.basis) 0 := by
  unfold claim trading Portfolio.pending CancelHealth.claim Rivalt.Risk.claim
  omega

theorem debtor (neg : claim x < 0) : 0 < debt x := by
  have := claimSplit x
  unfold debt
  omega

theorem bounded (ok : CrossDeficitPlan.ready a x) :
    debt x ≤ 2*10^32 ∧ debt x < 2^127 := by
  obtain ⟨fund,pnl,_⟩ := ok
  simp only [Portfolio.within,Portfolio.coefficientLimit,Bool.and_eq_true,decide_eq_true_eq] at fund pnl
  unfold debt
  omega

theorem checked (success : scan a xs = (z,true)) (old : ∀ x ∈ a.additions, changeable x) :
    (∀ x ∈ xs, debt x ≤ 2*10^32 ∧ debt x < 2^127) ∧
    ∀ x ∈ z.additions, changeable x := by
  induction xs generalizing a with
  | nil =>
    rw [scan] at success
    cases success
    exact ⟨by simp,old⟩
  | cons x xs ih =>
    rw [scan] at success
    split at success
    · rename_i ok
      have add : ∀ y ∈ (next a x).additions, changeable y := by
        rw [next]
        split
        · rename_i add
          simp only [List.mem_append,List.mem_singleton]
          rintro y (h|rfl)
          · exact old y h
          · exact (ok.2.2 add).1
        · exact old
      obtain ⟨cap,changed⟩ := ih success add
      exact ⟨fun y h => (List.mem_cons.mp h).elim (fun e => e.symm ▸ bounded ok) (cap y),changed⟩
    · cases success

def owing (a : Track) (x : Item) := decide (fresh a x)
def discount (a : Track) (x : Item) :=
  if fresh a x ∨ byte x.risk.raw 213 ≠ 0 then max (claim x) 0 else 0

theorem unaffected (later : ∀ y ∈ xs, mid x < mid y) :
    xs.filter (owing (next a x)) = xs.filter (owing a) ∧
    xs.map (discount (next a x)) = xs.map (discount a) := by
  induction xs with
  | nil => exact ⟨rfl,rfl⟩
  | cons y ys ih =>
    obtain ⟨one,two⟩ := ih (fun z hz => later z (by simp [hz]))
    have far := later y (by simp)
    have same : fresh (next a x) y ↔ fresh a y := by
      rw [fresh,CrossDeficitHolds.step,fresh]
      have ne : mid y ≠ mid x := by omega
      simp [ne]
    have debtEq : owing (next a x) y = owing a y := by simp [owing,same]
    have discountEq : discount (next a x) y = discount a y := by simp [discount,same]
    simp only [List.filter_cons,List.map_cons,debtEq,discountEq,one,two,and_self]

theorem exact (success : scan a xs = (z,true)) (ordered : (xs.map mid).Pairwise (· < ·)) :
    z.additions = a.additions ++ xs.filter (owing a) ∧
    z.withheld = a.withheld + (xs.map (discount a)).sum := by
  induction xs generalizing a with
  | nil =>
    rw [scan] at success
    cases success
    simp
  | cons x xs ih =>
    rw [scan] at success
    split at success
    · rw [List.map_cons,List.pairwise_cons] at ordered
      obtain ⟨one,two⟩ := ih success ordered.2
      obtain ⟨filter,map⟩ := unaffected (x:=x) (a:=a) (xs:=xs)
        (fun y hy => ordered.1 (mid y) (List.mem_map.mpr ⟨y,hy,rfl⟩))
      rw [filter] at one
      rw [map] at two
      rw [one,two,List.filter_cons,List.map_cons,List.sum_cons]
      by_cases add : fresh a x
      · rw [next,ite_eq_left add,discount,ite_eq_left (Or.inl add)]
        simp [owing,add,Int.add_assoc]
      · by_cases normal : byte x.risk.raw 213 = 0 <;> simp [next,owing,discount,add,normal,Int.add_assoc]
    · cases success

end Program.CrossDeficitScan
