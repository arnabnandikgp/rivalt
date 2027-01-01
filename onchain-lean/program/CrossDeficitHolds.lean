import CrossDeficitPlan

namespace Program.CrossDeficitHolds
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
open CrossDeficitPlan (Track fresh next scan addMarket)
variable {a z : Track} {i j : Nat} {ls : List Nat}

theorem inserted : i ∈ addMarket j ls ↔ i = j ∨ i ∈ ls := by
  induction ls with
  | nil => simp [addMarket]
  | cons h t ih =>
    rw [addMarket]
    split <;> simp [ih,or_left_comm]

theorem length : (addMarket j ls).length = ls.length+1 := by
  induction ls with
  | nil => rfl
  | cons h t ih =>
    rw [addMarket]
    split <;> simp [ih]

theorem sorted (order : ls.Pairwise (· < ·)) (new : j ∉ ls) :
    (addMarket j ls).Pairwise (· < ·) := by
  induction ls with
  | nil => simp [addMarket]
  | cons h t ih =>
    obtain ⟨lower,ok⟩ := List.pairwise_cons.mp order
    obtain ⟨ne,missing⟩ := (show j ≠ h ∧ j ∉ t by simpa using new)
    rw [addMarket]
    split
    · refine List.pairwise_cons.mpr ⟨?_,ih ok missing⟩
      intro y member
      rcases inserted.mp member with rfl|old
      · assumption
      · exact lower y old
    · refine List.pairwise_cons.mpr ⟨?_,order⟩
      intro y member
      rcases List.mem_cons.mp member with rfl|old
      · omega
      · have := lower y old;omega

theorem step : i ∈ (next a x).markets ↔ i ∈ a.markets ∨ (i = mid x ∧ 0 < debt x) := by
  rw [next]
  split
  · rename_i add
    rw [inserted]
    simp [add.1,or_comm]
  · rename_i no
    refine ⟨Or.inl,?_⟩
    rintro (old|h)
    · exact old
    obtain ⟨rfl,pos⟩ := h
    exact Classical.byContradiction (fun ne => no ⟨pos,ne⟩)

theorem stable (ok : CrossDeficitPlan.ready a x) (order : a.markets.Pairwise (· < ·))
    (cap : a.markets.length ≤ 16) :
    (next a x).markets.Pairwise (· < ·) ∧ (next a x).markets.length ≤ 16 ∧
    (next a x).markets.length + a.additions.length =
      a.markets.length + (next a x).additions.length := by
  rw [next]
  split
  · rename_i add
    have := (ok.2.2 add).2
    exact ⟨sorted order add.2,by rw [length];omega,by simp [length];omega⟩
  · exact ⟨order,cap,rfl⟩

theorem extension (success : scan a xs = (z,true)) :
    i ∈ z.markets ↔ i ∈ a.markets ∨ ∃ x ∈ xs, i = mid x ∧ 0 < debt x := by
  induction xs generalizing a with
  | nil =>
    rw [scan] at success
    cases success
    simp
  | cons x xs ih =>
    rw [scan] at success
    split at success
    · rw [ih success,step]
      simp [or_assoc]
    · cases success

theorem bounds (success : scan a xs = (z,true)) (order : a.markets.Pairwise (· < ·))
    (cap : a.markets.length ≤ 16) :
    z.markets.Pairwise (· < ·) ∧ z.markets.length ≤ 16 ∧
    z.markets.length + a.additions.length = a.markets.length + z.additions.length := by
  induction xs generalizing a with
  | nil =>
    rw [scan] at success
    cases success
    exact ⟨order,cap,rfl⟩
  | cons x xs ih =>
    rw [scan] at success
    split at success
    · rename_i ok
      obtain ⟨new,sz,diff⟩ := stable ok order cap
      obtain ⟨ord,lim,eq⟩ := ih success new sz
      exact ⟨ord,lim,by omega⟩
    · cases success

end Program.CrossDeficitHolds
