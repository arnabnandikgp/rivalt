import Venue.Proofs

/-! Concrete checks of the domains and limits of the public model statements.
None of these asserts reachability of a serialized Solana account. -/
namespace Venue.Witnesses
open Rivalt Payout Routing Execution

theorem nonemptyBook :
    let b : Book := ⟨⟨0, 30, 30, 0⟩, ⟨100, 50, 12, 8⟩⟩
    b.ok ∧ Commit b (Change.withdraw.apply b 25) :=
  ⟨by unfold Book.ok Market.ok Custody.ok; decide,
   .run .withdraw _ _ (by simp [Change.enabled])⟩

def incident : Gate := ⟨true, 0, 0, 0, 0⟩
def both (pool : Nat) : State := ⟨[⟨50, 0⟩, ⟨50, 0⟩], pool⟩

theorem bothOrders :
    let a : State := ⟨[⟨0, 50⟩, ⟨50, 0⟩], 50⟩
    let b : State := ⟨[⟨50, 0⟩, ⟨0, 50⟩], 50⟩
    let paid : State := ⟨[⟨0, 50⟩, ⟨0, 50⟩], 0⟩
    Step incident (both 100) a ∧ Step incident a paid ∧
    Step incident (both 100) b ∧ Step incident b paid := by
  have clear : incident.clear := ⟨rfl, rfl, rfl, rfl, rfl⟩
  have first (tail : List Slot) :
      Pay (⟨50, 0⟩ :: tail) (⟨0, 50⟩ :: tail) 50 :=
    .first ⟨50, 0⟩ tail 50 (by decide) (by decide)
  intro a b _
  exact ⟨Step.pay (s := both 100) clear (by rfl) (first [⟨50, 0⟩]),
         Step.pay (s := a) clear (by rfl) (.later ⟨0, 50⟩ (first [])),
         Step.pay (s := both 100) clear (by rfl) (.later ⟨50, 0⟩ (first [])),
         Step.pay (s := b) clear (by rfl) (first [⟨0, 50⟩])⟩

theorem noPreferenceAt80 : ¬ ∃ t, Step incident (both 80) t :=
  Proofs.noShortcut.2 _ _ (by decide)

theorem withoutCapital :
    (Default.collect 24 [70,70]).remaining = [46,70] ∧
    ¬ ∃ left paid : Nat, left + paid = 24 ∧ 140 ≤ paid :=
  ⟨rfl, Default.shortfall 24 0 140 (by decide)⟩

def sell : Order := ⟨[reg 1, reg 2, reg 3], false, 2, 4995, 2⟩
def offers := plan false 501 275 0 2499 2500 2501 275

/-- FV07E has a feasible alternative even though the four-check budget refuses. -/
theorem fifthCheck :
    let routes := splits.map offers
    let winner := offers (1,0,1)
    checks sell none routes = 5 ∧
    bounded sell routes [1,2,3] = .error () ∧
    execute sell routes [1,2,3] = some winner ∧ net sell winner = 4999 ∧
    bounded sell [winner] [1,2,3] = .ok (some winner) ∧
    bounded sell [winner] [2,3] = .ok none := by
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl⟩

end Venue.Witnesses
