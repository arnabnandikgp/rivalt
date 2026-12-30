import TickDelta

namespace Program.TickRemainder
open LeanSVM Venue Venue.Tick TickDelta TickInspect

/-! Same-cell replacement also checks the intermediate cell. Derive its
backing from the constituent funded balances, including when the
removed member was the last one. -/
def exactCash (xs : List Member) := (xs.map (·.cash)).sum
def wholeCash (xs : List Member) := (xs.map (fun m => m.cash/Portfolio.unit)).sum

structure Funds (c : Cell) (xs : List Member) : Prop where
  count : c.count = xs.length
  cash : c.cash = exactCash xs
  whole : c.whole = wholeCash xs
  funded : ∀ m ∈ xs, 0 ≤ m.cash

variable {c : Cell} {xs : List Member} {x : Member}

theorem residual (positive : ∀ m ∈ xs, 0 ≤ m.cash) :
    0 ≤ wholeCash xs ∧ 0 ≤ exactCash xs - wholeCash xs * Portfolio.unit ∧
    exactCash xs - wholeCash xs * Portfolio.unit ≤ xs.length*(Portfolio.unit-1) := by
  induction xs with
  | nil => simp [wholeCash,exactCash]
  | cons a xs ih =>
    have ok := positive a (by simp)
    have prior := ih (by intro m hm;exact positive m (List.mem_cons_of_mem _ hm))
    simp only [wholeCash,exactCash,List.map_cons,List.sum_cons,List.length_cons,
      Portfolio.unit,Int.natCast_add,Int.natCast_one] at prior ⊢
    omega

theorem remainder (v : backed c = true) (h : Funds c (x::xs)) :
    Funds (leave c x) xs ∧ backed (leave c x) = true := by
  have ok := h.funded x (by simp)
  have others : ∀ m ∈ xs, 0 ≤ m.cash := by
    intro m hm
    exact h.funded m (List.mem_cons_of_mem _ hm)
  obtain ⟨count,cash,whole,_⟩ := h
  simp only [exactCash,wholeCash,List.map_cons,List.sum_cons,List.length_cons] at count cash whole
  have post : Funds (leave c x) xs := by
    refine ⟨?_,?_,?_,others⟩ <;> simp only [leave,wholeCash,exactCash] <;> omega
  have rest := residual others
  simp only [backed,Bool.and_eq_true,decide_eq_true_eq] at v ⊢
  refine ⟨post,?_⟩
  rw [post.count,post.cash,post.whole]
  unfold exactCash wholeCash Portfolio.unit at *
  omega

theorem bounded (v : valid c x.q) (h : Limits x) :
    0 ≤ c.whole ∧ c.whole ≤ 10^15 ∧
    0 ≤ x.cash/Portfolio.unit ∧ x.cash/Portfolio.unit ≤ 10^15 ∧
    (leave c x).q.natAbs < 2^127 ∧ (leave c x).weight.natAbs < 2^127 ∧
    ∀ stay, (join c x stay).q.natAbs < 2^127 ∧ (join c x stay).weight.natAbs < 2^127 ∧
      0 ≤ (join c x stay).cash ∧ (join c x stay).cash < 2^128 ∧
      0 ≤ (join c x stay).whole ∧ (join c x stay).whole < 2^64 := by
  have back := v.2.2.1
  have env := (TickProof.envelope c).mp v.2.2.2
  obtain ⟨_,_,_,_⟩ := h
  simp only [backed,Bool.and_eq_true,decide_eq_true_eq] at back
  simp only [join,leave,Portfolio.unit] at back ⊢
  refine ⟨?_,?_,?_,?_,?_,?_,fun stay => ?_⟩ <;> omega

end Program.TickRemainder
