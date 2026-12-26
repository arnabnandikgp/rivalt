import Venue.Headline
import Venue.Never
import Venue.Exit

namespace Venue.Proofs
open Rivalt Payout Routing

theorem conservation : Headline.Conservation := by
  intro _ _ ok steps
  obtain ⟨⟨⟨lots, nonneg, claims⟩, custody⟩, surplus, _⟩ := journalTrace ok steps
  exact ⟨lots, claims, nonneg, custody, surplus⟩

theorem fundedWithdrawal : Headline.FundedWithdrawal := Risk.withdrawBound

theorem oneBudget : Headline.OneBudget := by
  intro cash debts
  obtain ⟨c, d, remaining, finalCash⟩ := Default.singleBudget cash debts
  have lengths (budget : Nat) (xs : List Nat) :
      (Default.collect budget xs).paid.length = xs.length ∧
      (Default.collect budget xs).remaining.length = xs.length := by
    induction xs generalizing budget with
    | nil => exact ⟨rfl, rfl⟩
    | cons x xs ih =>
      obtain ⟨p, r⟩ := ih (budget - min budget x)
      exact ⟨congrArg Nat.succ p, congrArg Nat.succ r⟩
  refine ⟨c, d, remaining, (lengths cash debts).1, (lengths cash debts).2, ?_⟩
  intro before after debt eq
  subst debts
  clear c d remaining finalCash
  induction before generalizing cash with
  | nil => simp [Default.collect]
  | cons x xs ih =>
    have budget : cash - min cash x - xs.sum = cash - (x + xs.sum) := by omega
    have slot := ih (cash - min cash x)
    rw [budget] at slot
    simpa only [List.cons_append, List.length_cons, List.sum_cons, Default.collect,
      List.getElem?_cons_succ] using slot

theorem signedFill : Never.SignedFill := by
  intro o routes pages w ok
  unfold Execution.bounded at ok
  split at ok
  · contradiction
  injection ok with executed
  obtain ⟨makers, legs, quantity, signed, fees, price⟩ := limits executed
  exact ⟨makers, legs, quantity, signed, fees, price, (committed executed).2⟩

theorem noDowngrade : Never.NoDowngrade := by
  rintro o routes pages w p winner needed absent ⟨r, ok⟩
  unfold Execution.bounded at ok
  rw [missingPage winner needed absent] at ok
  split at ok <;> simp at ok

theorem scopedHolds : Never.ScopedHolds := by
  intro h m remaining
  obtain ⟨other, own, _⟩ := Default.scope h m remaining
  exact ⟨other, own⟩

theorem noShortcut : Never.NoShortcut := by
  constructor
  · intro cash claim solvent
    simp [Default.evidence, Int.not_lt.mpr solvent]
  · intro s g gap
    exact blocked (.inr (Nat.ne_of_lt gap))

/-- Lift a payment past an arbitrary prefix of already finished beneficiaries. -/
theorem fundSuffix (g : Gate) (clear : g.clear) (todo left : List Slot)
    (pool : Nat) (covered : backed ⟨left ++ todo, pool⟩) (emptyLeft : due left = 0) :
    ∃ n ≤ todo.length, Exit.Payments g ⟨left ++ todo, pool⟩ ⟨left ++ todo.map finish, 0⟩ n := by
  induction todo generalizing left pool with
  | nil =>
    simp only [backed, List.append_nil, emptyLeft] at covered
    subst pool
    exact ⟨0, Nat.le_refl _, .done _⟩
  | cons p todo ih =>
    have nextEmpty : due (left ++ [finish p]) = 0 := by
      have add (xs : List Slot) : due (xs ++ [finish p]) = due xs := by
        induction xs with
        | nil => rfl
        | cons x xs h => simp only [List.cons_append, due, h]
      exact (add left).trans emptyLeft
    by_cases pos : 0 < p.owed
    · have move : Pay (left ++ p :: todo) (left ++ finish p :: todo) p.owed :=
        by simpa [finish] using Payment.prefixPay (Pay.first p todo p.owed pos (Nat.le_refl _)) left
      have step := Step.pay clear covered move
      have next := (permitted step).2.2.1
      obtain ⟨n, bound, rest⟩ := ih (left ++ [finish p]) (pool - p.owed)
        (by simpa using next) nextEmpty
      simp only [List.append_assoc, List.singleton_append] at rest
      exact ⟨n + 1, Nat.succ_le_succ bound, .next step rest⟩
    · have same : finish p = p := by
        have zero : p.owed = 0 := by omega
        cases p
        simp_all only [finish, Nat.add_zero]
      obtain ⟨n, bound, rest⟩ := ih (left ++ [finish p]) pool
        (by simpa [same] using covered) nextEmpty
      refine ⟨n, Nat.le.step bound, ?_⟩
      simpa [same] using rest

theorem fundEveryone : Exit.FundEveryone := by
  intro g s t clear covered prefixSteps
  obtain ⟨ready, _, finalSlots⟩ := history covered prefixSteps
  rw [← finalSlots]
  exact fundSuffix g clear t.slots [] t.pool ready rfl

theorem noUnfundedExit : Exit.NoUnfundedExit := by
  intro cash slots gap
  exact Default.shortfall cash 0 (due slots) gap

end Venue.Proofs
