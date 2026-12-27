import Rivalt.Pilot

namespace Rivalt.Cash

def cap : Int := Pilot.cap
def max64 : Int := Pilot.max64
def scale : Int := 1000000000000

/-- The caller adds posted fees and settlement allocations. Zero for the
standalone primitive. All four values are in whole atoms. -/
structure Shard where
  owner : Int
  active : Int
  other : Int
  vault : Int
  deriving DecidableEq, Repr

def ready (s : Shard) : Prop :=
  0 ≤ s.owner ∧ s.owner ≤ s.active ∧ 0 ≤ s.other ∧
  s.active + s.other ≤ cap ∧ s.active + s.other ≤ s.vault ∧ s.vault ≤ max64

instance (s : Shard) : Decidable (ready s) := by unfold ready; infer_instance

def move (s : Shard) (delta : Int) : Option Shard :=
  if ready s ∧ delta ≠ 0 ∧ 0 ≤ s.owner + delta ∧
    s.active + s.other + delta ≤ cap ∧ s.vault + delta ≤ max64 then
    some { s with owner := s.owner + delta, active := s.active + delta,
                  vault := s.vault + delta }
  else none

theorem externalCash {s t : Shard} {d : Int} (h : move s d = some t) :
    ready t ∧ t.active - t.owner = s.active - s.owner ∧
    t.other = s.other ∧ t.vault - t.active = s.vault - s.active ∧
    move t (-d) = some s := by
  unfold move at h
  split at h
  · cases h
    simp only [ready] at *
    refine ⟨by omega, by omega, trivial, by omega, ?_⟩
    unfold move
    split
    · simp [← Int.sub_eq_add_neg]
    · simp only [ready] at *
      omega
  · contradiction

theorem projected {s t : Shard} {d : Int} (h : move s d = some t)
    (b : Book) (a : b.funds.active = s.active) (v : b.funds.vault = s.vault) :
    Commit b { b with funds := { b.funds with active := t.active, vault := t.vault } } := by
  unfold move at h
  split at h
  · cases h
    simp only [ready] at *
    by_cases pos : 0 ≤ d
    · have h := Commit.run .deposit b d (by simp [Change.enabled, pos])
      simpa only [Change.apply, a, v] using h
    · have h := Commit.run .withdraw b (-d) (by simp [Change.enabled]; omega)
      simpa [Change.apply, a, v] using h
  · contradiction

/-- Aggregate before rounding. Assign each market only the additional whole
debit incurred at its prefix, and any dust to the last nonzero debt. -/
def atoms (n : Int) := (n + scale - 1) / scale

theorem allocation (a b : Int) (ha : 0 ≤ a) (hb : 0 ≤ b) :
    let cost := atoms (a+b)
    let dust := cost * scale - (a+b)
    0 ≤ atoms a ∧ atoms a ≤ cost ∧ 0 ≤ dust ∧ dust < scale ∧
    atoms a + (cost - atoms a) = cost ∧ a+b+dust = cost*scale := by
  simp only [atoms, scale]
  omega

def withdrawal (c r x a b : Int) : Option (List Int) :=
  let total := atoms (a+b)
  let dust := total * scale - a - b
  if 0 ≤ r ∧ 0 < x ∧ 0 ≤ a ∧ 0 ≤ b ∧ c ≤ cap ∧ r + x + total ≤ c then
    some [c-total, atoms a, total-atoms a, a, b,
          if b = 0 then dust else 0, if b = 0 then 0 else dust]
  else none

theorem freeCash {c r x a b : Int} {out : List Int} (h : withdrawal c r x a b = some out) :
    r ≤ c - atoms (a+b) - x ∧ (a+b) ≤ (c-r-x)*scale := by
  simp only [withdrawal] at h
  split at h
  · simp only [atoms, scale] at *
    omega
  · contradiction

def inject (source vault pool n : Int) : Option (List Int) :=
  if 0 < n ∧ n ≤ source ∧ source ≤ cap ∧ 0 ≤ pool ∧ pool ≤ vault ∧ vault + n ≤ cap then
    some [source-n, vault+n, pool+n, 0, n*scale, n*scale]
  else none

theorem injection {s v p n : Int} {out : List Int} (h : inject s v p n = some out) :
    out = [s-n, v+n, p+n, 0, n*scale, n*scale] ∧
    s-n + (v+n) = s+v ∧ 0 ≤ s-n ∧ p+n ≤ v+n ∧ v+n ≤ cap := by
  unfold inject at h
  split at h
  · cases h; exact ⟨rfl, by omega⟩
  · contradiction

def replay : List Int → Option (List Int)
  | [0, c, a, fees, pools, v, amount, w] => do
    let t ← move ⟨c, a, fees+pools, v⟩ (if w = 1 then -amount else amount)
    return [t.owner, t.active, t.vault]
  | [1, x, r] =>
    if 0 ≤ x ∧ x ≤ cap ∧ 0 ≤ r ∧ r < 4 then
      let out := feeStream [x.toNat] r.toNat
      some [out.1, out.2.1, out.2.2]
    else none
  | [2, c, r, x, a, b] => withdrawal c r x a b
  | [3, s, v, p, x] => inject s v p x
  | _ => none

end Rivalt.Cash
