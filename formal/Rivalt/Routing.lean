import Rivalt.Model

namespace Rivalt.Routing

structure Maker where
  id : Nat
  authority : Nat
  control : Nat
  shape : Nat
  depth : Nat
  deriving DecidableEq, Repr

structure Order where
  signed : List Maker
  buy : Bool
  quantity : Nat
  limit : Nat
  maxFee : Nat
  deriving Repr

structure Leg where
  current : Maker
  live : Bool
  lots : Nat
  gross : Nat
  deriving DecidableEq, Repr

/-- Positive legs in increasing registration order. The adapter supplies
authoritative quotes, the admission result and required risk pages. -/
structure Route where
  legs : List Leg
  admitted : Bool
  pages : List Nat
  deriving DecidableEq, Repr

def fee (gross : Nat) := (gross + 4999) / 5000
def gross (r : Route) := (r.legs.map Leg.gross).sum
def lots (r : Route) := (r.legs.map Leg.lots).sum
def net (o : Order) (r : Route) :=
  if o.buy then gross r + fee (gross r) else gross r - fee (gross r)

theorem feeCeiling (n : Nat) :
    fee n * 5000 ≥ n ∧ fee n * 5000 < n + 5000 ∧ fee n ≤ n := by
  unfold fee
  omega

def ordered : List Nat → Bool
  | [] | [_] => true
  | a :: b :: xs => decide (a < b) && ordered (b :: xs)

def eligible (o : Order) (r : Route) : Prop :=
  o.signed.length ≤ 3 ∧ ordered (o.signed.map Maker.id) = true ∧
  (∀ m ∈ o.signed, 0 < m.authority ∧ 0 < m.control ∧ 0 < m.shape ∧ 0 < m.depth) ∧
  0 < o.quantity ∧ o.quantity ≤ 200000000 ∧
  r.legs.length ≤ 2 ∧ ordered (r.legs.map (fun l => l.current.id)) = true ∧
  (∀ l ∈ r.legs, l.current ∈ o.signed ∧ l.live = true ∧ 0 < l.lots ∧ 0 < l.gross) ∧
  lots r = o.quantity ∧ gross r ≤ 1000000000000000 ∧
  fee (gross r) ≤ o.maxFee ∧
  (if o.buy then net o r ≤ o.limit else o.limit ≤ net o r) ∧
  r.admitted = true

instance (o : Order) (r : Route) : Decidable (eligible o r) := by
  unfold eligible
  infer_instance

/-- Minimize cost on buys and negative proceeds on sells. -/
def score (o : Order) (r : Route) : Int :=
  if o.buy then (net o r : Int) else -(net o r : Int)

/-- Tie rank in sorted maker order. With at most two positive legs and
fixed quantity the first leg quantity determines the second. -/
def tie (a b : Route) : Bool :=
  if a.legs.length != b.legs.length then decide (a.legs.length < b.legs.length)
  else match a.legs, b.legs with
    | x :: xs, y :: ys =>
      if x.current.id != y.current.id then decide (x.current.id < y.current.id)
      else match xs, ys with
        | u :: _, v :: _ =>
          if u.current.id != v.current.id then decide (u.current.id < v.current.id)
          else decide (x.lots > y.lots)
        | _, _ => false
    | _, _ => false

def choose (o : Order) (a b : Route) : Route :=
  if score o a < score o b ∨ (score o a = score o b ∧ tie a b) then a else b

def best (o : Order) : List Route → Option Route
  | [] => none
  | a :: xs =>
    if eligible o a then
      match best o xs with
      | none => some a
      | some b => some (choose o a b)
    else best o xs

def optimal (o : Order) (xs : List Route) (w : Route) : Prop :=
  w ∈ xs ∧ eligible o w ∧ ∀ r ∈ xs, eligible o r → score o w ≤ score o r

def result (o : Order) (xs : List Route) : Option Route → Prop
  | none => ∀ r ∈ xs, ¬ eligible o r
  | some w => optimal o xs w

theorem compare (o : Order) (a b : Route) :
    (choose o a b = a ∨ choose o a b = b) ∧
    score o (choose o a b) ≤ score o a ∧ score o (choose o a b) ≤ score o b := by
  unfold choose
  split <;> simp <;> omega

theorem search (o : Order) (xs : List Route) : result o xs (best o xs) := by
  induction xs with
  | nil => simp [best, result]
  | cons a xs ih =>
    rw [best]
    by_cases ha : eligible o a
    · simp only [ha, ite_true]
      cases h : best o xs with
      | none =>
        rw [h] at ih
        simp only [result] at ih
        refine ⟨List.mem_cons_self, ha, ?_⟩
        intro r hr ok
        rcases List.mem_cons.mp hr with eq | rest
        · rw [eq]
          exact Int.le_refl _
        · exact (ih r rest ok).elim
      | some b =>
        rw [h] at ih
        obtain ⟨member, valid, low⟩ := ih
        obtain ⟨which, first, tail⟩ := compare o a b
        refine ⟨?_, ?_, ?_⟩
        · rcases which with e | e <;> simp [e, member]
        · rcases which with e | e <;> simp [e, ha, valid]
        · intro r hr ok
          rcases List.mem_cons.mp hr with eq | rest
          · rw [eq]
            exact first
          · exact Int.le_trans tail (low r rest ok)
    · simp only [ha, ite_false]
      cases h : best o xs with
      | none =>
        rw [h] at ih
        simp [result, ha] at *
        exact ih
      | some b =>
        rw [h] at ih
        obtain ⟨member, valid, low⟩ := ih
        refine ⟨List.mem_cons_of_mem a member, valid, ?_⟩
        intro r hr ok
        rcases List.mem_cons.mp hr with eq | rest
        · exact (ha (eq ▸ ok)).elim
        · exact low r rest ok

theorem feasible (o : Order) (xs : List Route) :
    (∃ w, best o xs = some w) ↔ ∃ r ∈ xs, eligible o r := by
  have h := search o xs
  cases eq : best o xs with
  | none =>
    rw [eq] at h
    simp [result] at *
    exact h
  | some w =>
    rw [eq] at h
    obtain ⟨member, valid, _⟩ := h
    exact ⟨fun _ => ⟨w, member, valid⟩, fun _ => ⟨w, rfl⟩⟩

def execute (o : Order) (xs : List Route) (pages : List Nat) : Option Route :=
  match best o xs with
  | none => none
  | some w => if ∀ p ∈ w.pages, p ∈ pages then some w else none

theorem committed {o : Order} {xs : List Route} {pages : List Nat} {w : Route}
    (h : execute o xs pages = some w) :
    optimal o xs w ∧ ∀ p ∈ w.pages, p ∈ pages := by
  have resultBest := search o xs
  unfold execute at h
  cases e : best o xs with
  | none => simp [e] at h
  | some r =>
    rw [e] at resultBest
    simp [e] at h
    obtain ⟨allPages, rfl⟩ := h
    exact ⟨resultBest, allPages⟩

theorem missingPage {o : Order} {xs : List Route} {pages : List Nat} {w : Route} {p : Nat}
    (h : best o xs = some w) (needed : p ∈ w.pages) (absent : p ∉ pages) :
    execute o xs pages = none := by
  have no : ¬ ∀ page ∈ w.pages, page ∈ pages := fun f => absent (f p needed)
  simp [execute, h, no]

theorem limits {o : Order} {xs : List Route} {pages : List Nat} {w : Route}
    (h : execute o xs pages = some w) :
    o.signed.length ≤ 3 ∧ w.legs.length ≤ 2 ∧ lots w = o.quantity ∧
    (∀ l ∈ w.legs, l.current ∈ o.signed ∧ l.live = true) ∧
    fee (gross w) ≤ o.maxFee ∧
    (if o.buy then net o w ≤ o.limit else o.limit ≤ net o w) := by
  obtain ⟨_, valid, _⟩ := (committed h).1
  obtain ⟨count, _, _, _, _, legs, _, members, qty, _, fees, price, _⟩ := valid
  exact ⟨count, legs, qty, fun l hl => ⟨(members l hl).1, (members l hl).2.1⟩, fees, price⟩

theorem direction {o : Order} {xs : List Route} {pages : List Nat} {w r : Route}
    (h : execute o xs pages = some w) (member : r ∈ xs) (valid : eligible o r) :
    if o.buy then net o w ≤ net o r else net o r ≤ net o w := by
  have low := (committed h).1.2.2 r member valid
  cases side : o.buy <;> simp [score, side] at * <;> omega

private def maker (id : Nat) : Maker := ⟨id, 1, 1, 1, 1⟩
private def order (buy : Bool) : Order :=
  ⟨[maker 1, maker 2, maker 3], buy, 3, if buy then 5003 else 4998, 2⟩
private def single (id amount page : Nat) : Route :=
  ⟨[⟨maker id, true, 3, amount⟩], true, [page]⟩
private def two : Route :=
  ⟨[⟨maker 1, true, 2, 3000⟩, ⟨maker 2, true, 1, 2000⟩], true, [10, 11]⟩
private def three : Route :=
  ⟨[⟨maker 1, true, 1, 1⟩, ⟨maker 2, true, 1, 1⟩, ⟨maker 3, true, 1, 1⟩], true, []⟩

-- An apparently cheaper outsider and a three-leg plan cannot win.
example : execute (order true) [single 9 10 10, three, single 3 5001 12, two] [10, 11] =
    some two := by decide
-- A missing winning page does not authorize the available worse alternative.
example : execute (order true) [single 3 5001 12, two] [12] = none := by decide
-- Sell proceeds are 4999 on both plans after the fee. Fewer legs win.
example : execute (order false) [two, single 3 5001 12] [10, 11, 12] =
    some (single 3 5001 12) := by decide
example : best (order true) [single 1 5002 10, single 2 9000 11] = none := by decide

end Rivalt.Routing
