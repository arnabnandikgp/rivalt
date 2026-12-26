import Rivalt.Pilot

namespace Rivalt.Payment

open Payout

/-- A canonical flat slot, using its net whole-atom entitlement. During
a request the ordered list is split at the selected beneficiary. -/
structure Row where
  shard : Nat
  slot : Slot
  deriving Repr, DecidableEq

structure Input where
  left : List Row
  target : Row
  right : List Row
  pool : Nat
  cash : Nat
  posted : Nat
  settlement : Nat
  earmarked : Nat
  vault : Nat
  gate : Gate
  /-- Nonzero sums of register blockers or failed scope/snapshot checks. -/
  blockers : Nat
  request : Nat
  minimum : Nat

def Input.rows (s : Input) := s.left ++ s.target :: s.right
def Input.state (s : Input) : State := ⟨s.rows.map Row.slot, s.pool⟩
def Input.allocated (s : Input) := s.cash + s.posted + s.settlement

def covered (s : Input) : Prop :=
  backed s.state ∧ s.pool + s.earmarked = s.settlement ∧
  s.allocated ≤ s.vault ∧ s.allocated ≤ Pilot.cap ∧ active s.state.slots ≤ s.cash

def clear (s : Input) : Prop := s.gate.clear ∧ s.blockers = 0 ∧ covered s

instance (s : Input) : Decidable (clear s) := by
  unfold clear Gate.clear covered backed
  infer_instance

/-- Reconstructed current register totals. Canonical membership, correctly
classified blockers and all relevant rows under the same lock are premises. -/
def plan (s : Input) : Option Nat :=
  if clear s then
    match Pilot.fund s.target.slot.owed s.target.slot.cash s.pool s.request s.minimum false with
    | some n => if n = 0 then none else some n
    | none => none
  else none

def Input.next (s : Input) (n : Nat) : Input :=
  { s with
    target := { s.target with slot := ⟨s.target.slot.owed - n, s.target.slot.cash + n⟩ }
    pool := s.pool - n, settlement := s.settlement - n, cash := s.cash + n }

def attempt (s : Input) : Input :=
  match plan s with
  | some n => s.next n
  | none => s

theorem refused (s : Input) (h : plan s = none) : attempt s = s := by
  simp [attempt, h]

theorem slotBounds (s : Input) :
    s.target.slot.cash ≤ active s.state.slots ∧ s.target.slot.owed ≤ due s.state.slots := by
  simp only [Input.state, Input.rows, List.map_append, List.map_cons]
  induction s.left with
  | nil => simp [active, due]
  | cons p xs ih =>
    simp only [List.map_cons, List.cons_append, active, due]
    omega

theorem amount (s : Input) (n : Nat) :
    plan s = some n ↔ clear s ∧ s.request ≤ Pilot.cap ∧
    n = min s.target.slot.owed s.request ∧ 0 < n ∧ s.minimum ≤ n := by
  by_cases pre : clear s
  · obtain ⟨pool, reserved, _, cap, funded⟩ := pre.2.2
    have bounds := slotBounds s
    unfold Input.allocated at cap
    unfold backed at pool
    simp only [Input.state] at pool bounds funded
    have ok : plan s = some n ↔
        Pilot.fund s.target.slot.owed s.target.slot.cash s.pool s.request s.minimum false =
          some n ∧ 0 < n := by
      simp only [plan, pre, ite_true]
      cases Pilot.fund s.target.slot.owed s.target.slot.cash s.pool s.request s.minimum false with
      | none => simp
      | some v => by_cases zero : v = 0 <;> simp [zero] <;> omega
    rw [ok, Pilot.fundSpec]
    simp only [pre, true_and]
    omega
  · simp [plan, pre]

theorem prefixPay {x y : List Slot} {n : Nat} (move : Pay x y n) (xs : List Slot) :
    Pay (xs ++ x) (xs ++ y) n := by
  induction xs with
  | nil => exact move
  | cons p _ ih => exact .later p ih

theorem refines {s : Input} {n : Nat} (h : plan s = some n) :
    Step s.gate s.state (s.next n).state := by
  obtain ⟨pre, _, eq, pos, _⟩ := (amount s n).mp h
  apply Step.pay pre.1 pre.2.2.1
  simp only [Input.state, Input.rows, Input.next, List.map_append, List.map_cons]
  exact prefixPay (.first _ _ n pos (by omega)) _

theorem preserved {s : Input} {n : Nat} (h : plan s = some n) :
    clear (s.next n) ∧ (s.next n).allocated = s.allocated ∧
    (s.next n).vault = s.vault ∧ (s.next n).earmarked = s.earmarked ∧
    (s.next n).posted = s.posted ∧
    (s.next n).state.slots.map finish = s.state.slots.map finish := by
  obtain ⟨gate, blockers, _, reserved, vault, cap, funded⟩ := ((amount s n).mp h).1
  obtain ⟨_, _, ok, _, conserved, same⟩ := permitted (refines h)
  have en := (slotBounds s).2
  have coveredBefore := ((amount s n).mp h).1.2.2.1
  have eq := ((amount s n).mp h).2.2.1
  refine ⟨⟨gate, blockers, ok, ?_, ?_, ?_, ?_⟩, ?_, rfl, rfl, rfl, same⟩ <;>
    simp only [Input.allocated, Input.next, backed, Input.state] at * <;> omega

def credit (shard : Nat) (r : Row) := if r.shard = shard then r.slot.owed else 0
def member (shard : Nat) (r : Row) := if credit shard r > 0 then 1 else 0

/-- The register before the update is the full projection. Only the
beneficiary shard is touched. Retirement occurs exactly on final payment. -/
theorem register {s : Input} {n : Nat} (ok : plan s = some n) (k : Nat) :
    let debit := if s.target.shard = k then n else 0
    let retire := if s.target.shard = k ∧ s.target.slot.owed = n then 1 else 0
    ((s.next n).rows.map (credit k)).sum + debit = (s.rows.map (credit k)).sum ∧
    ((s.next n).rows.map (member k)).sum + retire = (s.rows.map (member k)).sum := by
  obtain ⟨_, _, eq, pos, _⟩ := (amount s n).mp ok
  have c := replaceField (credit k) s.left s.right s.target (s.next n).target
  have m := replaceField (member k) s.left s.right s.target (s.next n).target
  have live : 0 < s.target.slot.owed := by omega
  by_cases selected : s.target.shard = k
  · by_cases last : s.target.slot.owed = n
    · simp only [Input.rows, Input.next, member, credit, selected, last, pos, ite_true,
        Nat.sub_self, Nat.lt_irrefl, ite_false, and_self] at *
      omega
    · have rem : 0 < s.target.slot.owed - n := by omega
      simp only [Input.rows, Input.next, member, credit, selected, last, live, rem,
        ite_true, ite_false, and_false] at *
      omega
  · simp only [Input.rows, Input.next, member, credit, selected, ite_false,
      Nat.lt_irrefl, false_and] at *
    omega

theorem blocked (s : Input) (h : ¬ clear s) : plan s = none ∧ attempt s = s := by
  have no : plan s = none := by simp [plan, h]
  exact ⟨no, refused s no⟩

/-- Each new request can select any slot. A transition can enter a history
only at the exact economic projection of its current list and pool. -/
inductive Request (g : Gate) : State → State → Prop where
  | run (s : Input) (same : s.gate = g) : Request g s.state (attempt s).state

theorem replay {g : Gate} {a b : State} (h : Trace (Request g) a b) :
    Trace (Step g) a b := by
  induction h with
  | start => exact .start _
  | commit _ last ih =>
    cases last with
    | run s same =>
      cases result : plan s with
      | none => rw [refused s result]; exact ih
      | some n =>
        have step := refines result
        rw [same] at step
        simp only [attempt, result]
        exact .commit ih step

theorem terminal {g : Gate} {a b : State} (start : backed a)
    (h : Trace (Request g) a b) (emptyPool : b.pool = 0) :
    b = ⟨a.slots.map finish, 0⟩ :=
  uniqueEnd start (replay h) emptyPool

/-- Signed trading and funding net once before a positive payment.
Amounts here can be subatoms as long as all three use the same unit. -/
def categories (trading funding paid : Int) : Int × Int :=
  let offset :=
    if trading > 0 ∧ funding < 0 then min trading (-funding)
    else if trading < 0 ∧ funding > 0 then -min (-trading) funding
    else 0
  let prepared := trading - offset
  let fromTrading := min (max prepared 0) paid
  (prepared - fromTrading, funding + offset - (paid - fromTrading))

theorem categorySplit (t f n : Int) (pos : 0 < n) (enough : n ≤ t + f) :
    let out := categories t f n
    0 ≤ out.1 ∧ 0 ≤ out.2 ∧ out.1 + out.2 = t + f - n ∧
    out.1 = max 0 (min t (t+f) - n) ∧ out.2 = min (max 0 f) (t + f - n) := by
  unfold categories
  dsimp only
  split
  · omega
  · split <;> omega

end Rivalt.Payment
