import Rivalt.Routing

namespace Rivalt.Execution
open Routing

/-- Flat admission at mark 2500, with one percent extra maker stress.
Promised profit contributes nothing to admission. -/
def admits (cash pnl initial stress : Int) : Prop :=
  initial + stress ≤ cash + min pnl 0

instance (cash pnl initial stress : Int) : Decidable (admits cash pnl initial stress) := by
  unfold admits
  infer_instance

theorem funded (cash pnl im stress : Int) :
    admits cash pnl im stress ↔ im + stress ≤ cash ∧ im + stress ≤ cash + pnl := by
  unfold admits
  omega

/-- Balanced quantities and basis at one marked snapshot. -/
theorem matched (a b x y mark cash paid : Int) :
    let q := a+b
    let cost := x+y
    q - a - b = 0 ∧
    (q * mark - cost) + (x - a * mark) + (y - b * mark) = 0 ∧
    (cash - paid) + paid = cash := by
  simp only [Int.add_mul]
  omega

def reg (id : Nat) : Maker := ⟨id,1,1,1,1⟩

def leg (id price lots state : Nat) : Leg :=
  let current := if id = 1 ∧ state = 2 then {reg id with depth := 2} else reg id
  ⟨current, decide (id ≠ 1 ∨ state ≠ 1), lots, lots * price⟩

def pnl (buy : Bool) (n amount : Nat) : Int :=
  let delta := (n : Int) * 2500 - amount
  if buy then delta else -delta

def plan (buy : Bool) (cash capital state a b c second : Nat) (split : Nat × Nat × Nat) : Route :=
  let positive := [leg 1 a split.1 state, leg 2 b split.2.1 state,
                   leg 3 c split.2.2 state].filter (fun l => l.lots != 0)
  let value := (positive.map Leg.gross).sum
  let makerOk := fun (l : Leg) =>
    let funds : Int := if l.current.id = 1 then capital else if l.current.id = 2 then second else 555
    decide (admits funds (-pnl buy l.lots l.gross) (250 * (l.lots : Int)) (25 * (l.lots : Int)))
  let takerOk := decide (admits ((cash : Int) - fee value) (pnl buy 2 value) 500 0)
  ⟨positive, takerOk && positive.all makerOk, positive.map (fun l => l.current.id)⟩

def splits : List (Nat × Nat × Nat) :=
  [(2,0,0),(0,2,0),(0,0,2),(1,1,0),(1,0,1),(0,1,1)]

theorem exhaustive (a b c : Nat) :
    (a,b,c) ∈ splits ↔ a + b + c = 2 := by
  simp [splits]
  omega

/-- For two lots each pair has just one positive split. No interval or
quote limit binds. Price and fee checks precede admission. -/
def checks (o : Order) : Option Route → List Route → Nat
  | _, [] => 0
  | prev, r :: rest =>
    let improves : Bool := match prev with
      | none => true
      | some w => decide (score o r < score o w ∨ (score o r = score o w ∧ tie r w))
    if improves && decide (eligible o {r with admitted := true}) then
      1 + checks o (if r.admitted then some r else prev) rest
    else checks o prev rest

def bounded (o : Order) (routes : List Route) (pages : List Nat) :
    Except Unit (Option Route) :=
  if checks o none routes > 4 then .error () else .ok (execute o routes pages)

theorem oneCheckPerPlan (o : Order) (prev : Option Route) (routes : List Route) :
    checks o prev routes ≤ routes.length := by
  induction routes generalizing prev with
  | nil => simp [checks]
  | cons r rest ih =>
    rw [checks.eq_def, List.length_cons]
    dsimp only
    have h := ih (if r.admitted then some r else prev)
    have h' := ih prev
    cases prev <;> simp only <;> split <;> omega

theorem withinBudget (o : Order) (routes : List Route) (pages : List Nat)
    (small : routes.length ≤ 4) :
    bounded o routes pages = .ok (execute o routes pages) := by
  have := oneCheckPerPlan o none routes
  unfold bounded
  split <;> first | omega | rfl

/-- With two lots, the model's supplied list contains every allocation.
After page checks the selected plan still minimizes cost over all
financially eligible splits, even those with missing pages. -/
theorem bestTwo (o : Order) (build : Nat × Nat × Nat → Route)
    (pages : List Nat) (w : Route)
    (ok : bounded o (splits.map build) pages = .ok (some w)) :
    w.admitted = true ∧ (∀ p ∈ w.pages, p ∈ pages) ∧
    ∀ a b c : Nat, a + b + c = 2 → eligible o (build (a,b,c)) →
      score o w ≤ score o (build (a,b,c)) := by
  unfold bounded at ok
  split at ok
  · contradiction
  injection ok with executed
  obtain ⟨⟨_, valid, better⟩, ready⟩ := committed executed
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,_,admitted⟩ := valid
  refine ⟨admitted, ready, ?_⟩
  intro a b c size eligiblePlan
  exact better _ (List.mem_map.mpr ⟨(a,b,c),(exhaustive a b c).mpr size,rfl⟩) eligiblePlan

def amountAt (w : Route) (id : Nat) : Nat :=
  ((w.legs.filter (fun l => l.current.id == id)).map Leg.lots).sum

def replay : List Int → Option (List Int)
  | [kind,side,cash,capital,state,a,b,c,second,lim,cap,missing] => do
    let buy := decide (side = 1)
    let o : Order := ⟨[reg 1, reg 2, reg 3],buy,2,lim.toNat,cap.toNat⟩
    let allocations := if kind = 0 then splits else [(1,1,0)]
    let routes := allocations.map (plan buy cash.toNat capital.toNat state.toNat
      a.toNat b.toNat c.toNat second.toNat)
    let pages := if missing = 1 then [2,3] else [1,2,3]
    let fields := fun (w : Route) => ([
      amountAt w 1,amountAt w 2,amountAt w 3,gross w,fee (gross w),net o w,
      cash - fee (gross w),if buy then 2 else -2,
      if buy then (gross w : Int) else -(gross w : Int)] : List Int)
    match bounded o routes pages with
    | .error _ => some (-1 :: (((execute o routes pages).map fields).getD []))
    | .ok result => result.map fields
  | _ => none

end Rivalt.Execution
