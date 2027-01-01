import CrossDeficitTable

namespace Program.CrossDeficitVisible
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
open CrossDeficitPlan (Track fresh first next addMarket)
variable {acc : Track} {ls : List Nat} {space : Nat}

/-- The destination may contain fewer slots than the policy maximum.
The runtime still tries the remaining market gates before serialization.
Every later input id is distinct from the ids skipped for lack of space. -/
structure View (space : Nat) (acc : Track) (ls : List Nat) (xs : List Item) : Prop where
  sorted : ls.Pairwise (· < ·)
  cap : ls.length ≤ 16
  fits : 103 + 4*ls.length ≤ space
  complete : 103 + 4*acc.markets.length ≤ space → ls = acc.markets
  prior : ∀ y ∈ xs, mid y ∈ ls ↔ mid y ∈ acc.markets

theorem initial (order : (held b).Pairwise (· < ·)) (cap : prior b ≤ 16)
    (fits : 103+4*prior b ≤ b.s.raw.data.length) :
    View b.s.raw.data.length (first b) (held b) xs :=
  ⟨order,by rw [CrossDeficitScope.priorCount];exact cap,
    by rw [CrossDeficitScope.priorCount];exact fits,fun _ => rfl,fun _ _ => Iff.rfl⟩

def write (space : Nat) (acc : Track) (ls : List Nat) (x : Item) :=
  if fresh acc x ∧ 103+4*(acc.markets.length+1) ≤ space then addMarket (mid x) ls else ls

theorem advance (h : View space acc ls (x::xs))
    (order : ((x::xs).map mid).Pairwise (· < ·)) (valid : CrossDeficitPlan.ready acc x) :
    View space (next acc x) (write space acc ls x) xs := by
  have later (y : Item) (member : y ∈ xs) : mid y ≠ mid x := by
    rw [List.map_cons,List.pairwise_cons] at order
    exact (Nat.ne_of_lt (order.1 _ (List.mem_map_of_mem member))).symm
  by_cases add : fresh acc x
  · rw [next,ite_eq_left add,write]
    by_cases room : 103+4*(acc.markets.length+1) ≤ space
    · rw [ite_eq_left (And.intro add room),h.complete (by omega)]
      have cap := (valid.2.2 add).2
      have sorted : acc.markets.Pairwise (· < ·) := by
        rw [←h.complete (by omega)]
        exact h.sorted
      exact ⟨CrossDeficitHolds.sorted sorted add.2,by rw [CrossDeficitHolds.length];omega,
        by rw [CrossDeficitHolds.length];exact room,fun _ => rfl,fun _ _ => Iff.rfl⟩
    · rw [ite_eq_right (fun yes => room yes.2)]
      refine ⟨h.sorted,h.cap,h.fits,?_,?_⟩
      · change 103 + 4*(addMarket (mid x) acc.markets).length ≤ _ → _
        rw [CrossDeficitHolds.length]
        exact fun ok => (room ok).elim
      · intro y member
        change mid y ∈ ls ↔ mid y ∈ addMarket (mid x) acc.markets
        rw [CrossDeficitHolds.inserted,or_iff_right (later y member)]
        exact h.prior _ (by simp [member])
  · rw [write,ite_eq_right (fun yes => add yes.1),next,ite_eq_right add]
    exact ⟨h.sorted,h.cap,h.fits,h.complete,fun y mem => h.prior y (by simp [mem])⟩

end Program.CrossDeficitVisible
