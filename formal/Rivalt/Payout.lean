import Rivalt.Conservation

namespace Rivalt.Payout

/-- Stable beneficiary slots. A paid slot stays in this mathematical list even
when the register retires its contribution. All amounts here are whole atoms. -/
structure Slot where
  owed : Nat
  cash : Nat
  deriving DecidableEq, Repr

def due : List Slot → Nat
  | [] => 0
  | p :: xs => p.owed + due xs

def active : List Slot → Nat
  | [] => 0
  | p :: xs => p.cash + active xs

def finish (p : Slot) : Slot := ⟨0, p.cash + p.owed⟩

inductive Pay : List Slot → List Slot → Nat → Prop where
  | first (p : Slot) (xs : List Slot) (n : Nat) (pos : 0 < n) (cap : n ≤ p.owed) :
    Pay (p :: xs) (⟨p.owed - n, p.cash + n⟩ :: xs) n
  | later {xs ys : List Slot} {n : Nat} (p : Slot) (h : Pay xs ys n) :
    Pay (p :: xs) (p :: ys) n

theorem entry {xs ys : List Slot} {n : Nat} (h : Pay xs ys n) :
    0 < n ∧ due ys + n = due xs ∧ active ys = active xs + n ∧
    ys.map finish = xs.map finish := by
  induction h with
  | first p xs n pos cap =>
    simp [due, active, finish]
    omega
  | later p _ ih =>
    simp only [due, active, List.map_cons, ih.2.2.2]
    exact ⟨ih.1, by omega, by omega, trivial⟩

theorem payable (xs : List Slot) (positive : 0 < due xs) :
    ∃ ys n, Pay xs ys n := by
  induction xs with
  | nil => simp [due] at positive
  | cons p xs ih =>
    by_cases h : 0 < p.owed
    · exact ⟨_, _, .first p xs p.owed h (by omega)⟩
    · simp only [due] at positive
      obtain ⟨ys, n, pay⟩ := ih (by omega)
      exact ⟨_, n, .later p pay⟩

structure State where
  slots : List Slot
  pool : Nat
  deriving DecidableEq, Repr

/-- A single verified incident with unchanged guard facts. -/
structure Gate where
  pendingIsolated : Bool
  crossHolds : Nat
  dust : Nat
  refunds : Nat
  casesOpen : Nat

def Gate.clear (g : Gate) : Prop :=
  g.pendingIsolated = true ∧ g.crossHolds = 0 ∧ g.dust = 0 ∧
  g.refunds = 0 ∧ g.casesOpen = 0

def backed (s : State) : Prop := s.pool = due s.slots

inductive Step (g : Gate) : State → State → Prop where
  | pay {s : State} {ys : List Slot} {n : Nat}
    (openGate : g.clear) (covered : backed s) (move : Pay s.slots ys n) :
    Step g s ⟨ys, s.pool - n⟩

theorem permitted {g : Gate} {s t : State} (h : Step g s t) :
    g.clear ∧ backed s ∧ backed t ∧ t.pool < s.pool ∧
    active t.slots + t.pool = active s.slots + s.pool ∧
    t.slots.map finish = s.slots.map finish := by
  cases h with
  | pay gate hs move =>
    obtain ⟨pos, debit, credit, same⟩ := entry move
    refine ⟨gate, hs, ?_, ?_, ?_, same⟩ <;> simp only [backed] at * <;> omega

theorem history {g : Gate} {s t : State} (hs : backed s) (h : Trace (Step g) s t) :
    backed t ∧ active t.slots + t.pool = active s.slots + s.pool ∧
    t.slots.map finish = s.slots.map finish := by
  induction h with
  | start => exact ⟨hs, rfl, rfl⟩
  | commit _ last ih =>
    obtain ⟨_, _, ht, _, total, same⟩ := permitted last
    exact ⟨ht, total.trans ih.2.1, same.trans ih.2.2⟩

/-- Every authorized move also realizes the payment journal, with a fixed
unavailable reserve and other active allocations disjoint from the slots. -/
def project (s : State) (base : Book) : Book :=
  { market := { base.market with claims := base.market.claims + due s.slots,
                                 resources := base.market.resources + s.pool }
    funds := { base.funds with active := base.funds.active + active s.slots } }

theorem journal {g : Gate} {s t : State} (h : Step g s t) (base : Book)
    (reserve : 0 ≤ base.market.resources) : Commit (project s base) (project t base) := by
  cases h with
  | @pay ys n _ hs move =>
    obtain ⟨pos, debit, credit, _⟩ := entry move
    unfold backed at hs
    have enable : Change.pay.enabled (project s base) n := by
      simp [Change.enabled, project]
      omega
    have eq : project ⟨ys, s.pool - n⟩ base = Change.pay.apply (project s base) n := by
      simp [project, Change.apply]
      <;> omega
    rw [eq]
    exact .run _ _ _ enable

theorem empty (xs : List Slot) (h : due xs = 0) : xs.map finish = xs := by
  induction xs with
  | nil => rfl
  | cons p xs ih =>
    simp [due] at h
    have eq : finish p = p := by
      unfold finish
      rw [h.1, Nat.add_zero]
      exact congrArg (fun n => Slot.mk n p.cash) h.1.symm
    simp only [List.map_cons, ih h.2, eq]

theorem uniqueEnd {g : Gate} {s t : State} (hs : backed s) (h : Trace (Step g) s t)
    (done : t.pool = 0) : t = ⟨s.slots.map finish, 0⟩ := by
  obtain ⟨ht, _, same⟩ := history hs h
  rw [empty t.slots (ht.symm.trans done)] at same
  rw [← same, ← done]

/-- Constructive progress from any valid prefix, assuming access to any
remaining beneficiary and no intervening changes to the incident. -/
theorem canFinish {g : Gate} (gate : g.clear) {s : State} (hs : backed s) :
    Trace (Step g) s ⟨s.slots.map finish, 0⟩ := by
  suffices ∀ t : State, Trace (Step g) s t → ∃ u, Trace (Step g) s u ∧ u.pool = 0 by
    obtain ⟨u, hu, done⟩ := this s (.start s)
    rw [uniqueEnd hs hu done] at hu
    exact hu
  intro t
  generalize bound : t.pool = k
  induction k using Nat.strongRecOn generalizing t with
  | ind k ih =>
    intro path
    have ht := (history hs path).1
    by_cases done : t.pool = 0
    · exact ⟨t, path, done⟩
    obtain ⟨ys, n, move⟩ := payable t.slots (by rw [← ht]; omega)
    have next := Step.pay gate ht move
    exact ih _ (bound ▸ (permitted next).2.2.2.1) _ rfl (.commit path next)

example : ¬ backed ⟨[⟨50, 0⟩, ⟨50, 0⟩], 99⟩ := by simp [backed, due]
example : backed ⟨[⟨50, 0⟩, ⟨50, 0⟩], 100⟩ := by rfl

/-- Apply independently to each nonnegative field of the live register.
This requires the actual old contribution, including its multiplicity. -/
theorem replaceField {α : Type} (field : α → Nat) (left right : List α) (old fresh : α) :
    let scan := fun xs : List α => (xs.map field).sum
    field old ≤ scan (left ++ old :: right) ∧
    scan (left ++ old :: right) - field old + field fresh =
      scan (left ++ fresh :: right) := by
  induction left with
  | nil => simp; omega
  | cons x xs ih =>
    simp only [List.cons_append, List.map_cons, List.sum_cons] at *
    omega

theorem zeroBlockers {α : Type} (block : α → Nat) (xs : List α) :
    (xs.map block).sum = 0 ↔ ∀ x ∈ xs, block x = 0 := by
  induction xs with
  | nil => simp
  | cons x xs ih => simp [ih]

theorem blocked {s : State} {g : Gate} (h : ¬g.clear ∨ s.pool ≠ due s.slots) :
    ¬ ∃ t, Step g s t := by
  rintro ⟨t, step⟩
  obtain ⟨hg, hs, _⟩ := permitted step
  exact h.elim (fun f => f hg) (fun f => f hs)

end Rivalt.Payout
