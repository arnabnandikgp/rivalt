import LaneCashDestination
import TickPath

namespace Program.LaneCashPlacement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open Governance (Env)
open LaneCashPrior (orders origin)
open LaneEndField (same)
open LaneCashHost (placement)
open LaneCashDestination (licensed fits)
variable {a : Accounts} {rows : List Raw} {req : Request} {e : Env} {plan : Plan} {q : Ptr}
    {change : Venue.Tick.Change} {raw rec : Raw} {loc : Venue.Tick.Location}
    {cell : Venue.Tick.Cell} {shard : Nat}

theorem pageFit (h : Venue.Tick.page e raw shard loc rec = some cell) :
    TickLocate.valid loc := by
  simp [Venue.Tick.page,guard,Option.bind_eq_some_iff] at h
  unfold TickLocate.valid
  exact ⟨h.1.1,h.1.2.1⟩

theorem findFit (h : Venue.Tick.find e raw shard loc rows = some (rec,cell)) :
    TickLocate.valid loc := by
  simp [Venue.Tick.find,Option.bind_eq_some_iff] at h
  obtain ⟨_,_,_,found⟩ := h
  exact pageFit found

theorem located {x y : Venue.Tick.Member} (q : x.q ≠ 0)
    (ok : Venue.Tick.migrate e raw rec rows x y false = some change) :
    TickLocate.valid (Venue.Tick.atTick y (read raw.data 46 8)) := by
  by_cases same : Venue.Tick.atTick x (read raw.data 46 8) =
      Venue.Tick.atTick y (read raw.data 46 8)
  · simp [Venue.Tick.migrate,q,same,guard,Option.bind_eq_some_iff,Prod.exists] at ok
    obtain ⟨_,_,_,_,_,found,_⟩ := ok
    exact findFit found
  · simp [Venue.Tick.migrate,q,TickPath.equal,same,guard,Option.bind_eq_some_iff,Prod.exists] at ok
    obtain ⟨_,_,_,_,_,_,_,_,_,_,_,found,_⟩ := ok
    exact findFit found

theorem necessary (ok : LaneCashPlan.plan e a rows req = some plan)
    (put : placement e a rows plan = some change) :
    licensed a = true ∧ fits a plan := by
  simp [placement,guard,Option.bind_eq_some_iff] at put
  obtain ⟨go,move,_⟩ := put
  refine ⟨by simp [licensed];exact Classical.or_iff_not_imp_left.mpr go,?_⟩
  cases off : orders a
  · refine Or.inr ?_
    by_cases flat : plan.position.q = 0
    · exact Or.inl flat
    · rw [off] at move
      have before : (origin a).q ≠ 0 := by
        rw [← (LaneCashEffects.invariant ok).2.2.1]
        exact flat
      exact Or.inr (located before move)
  · exact Or.inl off

theorem excluded (ok : LaneCashPlan.plan e a rows req = some plan)
    (bad : ¬(licensed a = true ∧ fits a plan)) : placement e a rows plan = none := by
  cases h : placement e a rows plan
  · rfl
  · exact False.elim (bad (necessary ok h))

end Program.LaneCashPlacement
