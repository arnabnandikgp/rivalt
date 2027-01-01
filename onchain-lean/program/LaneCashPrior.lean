import LaneCashAccess

namespace Program.LaneCashPrior
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open Governance (Env field)
open Venue.Tick (Member contribution atTick location find remove)
open Venue.Release (leg)

/-- The old cell must support removal before any claim log can be attempted.
No change is made until the new membership can also be placed. -/
def origin (a : Accounts) := contribution (leg a.position) (money a).cash (money a).fraction
def orders (a : Accounts) := read a.position.data 145 4 != 0
def shard (a : Accounts) := read a.execution.data 79 2
def width (a : Accounts) := read a.layout.data 46 8
def generation (a : Accounts) := read a.execution.data 100 8

def available (e : Env) (a : Accounts) (xs : List Raw) : Bool :=
  let loc := atTick (origin a) (width a)
  match find e a.layout (shard a) loc xs with
  | none => false
  | some (_,cell) => (remove cell (origin a) (generation a)).isSome

def witness (e : Env) (a : Accounts) (xs : List Raw) : Bool :=
  if orders a then byte a.execution 81 == 2 && read a.execution.data 92 16 == 0
  else if (origin a).q == 0 then byte a.execution 81 == 0
  else 0 < width a && width a ≤ 10^15 && 0 < generation a &&
    field a.execution 81 27 == location (atTick (origin a) (width a)) (generation a) &&
    available e a xs

def valid (e : Env) (a : Accounts) (xs : List Raw) :=
  Portfolio.validLeg (leg a.position) && LaneCashHealth.funded (money a).cash (money a).fraction &&
    shard a < read a.layout.data 54 2 && witness e a xs

variable {e : Env} {a : Accounts} {xs : List Raw}

theorem funded (ok : valid e a xs) :
    Portfolio.validLeg (leg a.position) ∧ (money a).cash ≤ LaneEndCredit.limit ∧
    (money a).fraction < LaneEndCredit.unit ∧ shard a < read a.layout.data 54 2 := by
  simp only [valid,Bool.and_eq_true,decide_eq_true_eq] at ok
  obtain ⟨⟨⟨legOk,funds⟩,range⟩,_⟩ := ok
  have capacity := (LaneCashHealth.funded_iff _ _).mp funds
  exact ⟨legOk,capacity.1,capacity.2.1,range⟩

theorem pending (ok : valid e a xs) (h : orders a = true) :
    byte a.execution 81 = 2 ∧ read a.execution.data 92 16 = 0 := by
  have hw := (Bool.and_eq_true _ _ |>.mp ok).2
  simpa only [witness,h,ite_true,Bool.and_eq_true,beq_iff_eq] using hw

theorem flat (ok : valid e a xs) (h : orders a = false) (z : (origin a).q = 0) :
    byte a.execution 81 = 0 := by
  have hw := (Bool.and_eq_true _ _ |>.mp ok).2
  simpa [witness,h,z] using hw

theorem live (ok : valid e a xs) (h : orders a = false) (q : (origin a).q ≠ 0) :
    0 < width a ∧ width a ≤ 10^15 ∧ 0 < generation a ∧
    field a.execution 81 27 = location (atTick (origin a) (width a)) (generation a) ∧
    ∃ page cell left,
      find e a.layout (shard a) (atTick (origin a) (width a)) xs = some (page,cell) ∧
      remove cell (origin a) (generation a) = some left ∧
      cell.generation = generation a ∧ left.count+1 = cell.count ∧
      left.cash + (origin a).cash = cell.cash := by
  have hw := (Bool.and_eq_true _ _ |>.mp ok).2
  simp [witness,h,q,available] at hw
  obtain ⟨⟨⟨⟨lo,hi⟩,gen⟩,tag⟩,site⟩ := hw
  split at site
  · contradiction
  · rename_i page cell found
    obtain ⟨left,out⟩ := Option.isSome_iff_exists.mp site
    obtain ⟨g,_,count,_,_,cash,_⟩ := Venue.Tick.removal out
    exact ⟨lo,hi,gen,tag,page,cell,left,found,out,g,count,cash⟩

end Program.LaneCashPrior
