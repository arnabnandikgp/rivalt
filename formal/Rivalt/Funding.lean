import Rivalt.Risk

namespace Rivalt.Funding

structure Index where
  epoch : Nat
  ticks : Int
  deriving DecidableEq, Repr

def finalize (s : Index) (expected now close grace seconds covered : Nat)
    (fresh : Bool) (delta : Int) : Option Index :=
  if expected ≠ s.epoch ∨ now < close then none
  else if 4 * seconds ≤ 5 * covered ∧ fresh then some ⟨s.epoch + 1, s.ticks + delta⟩
  else if now < close + grace then none else some ⟨s.epoch + 1, s.ticks⟩

theorem committed {s t : Index} {e now close grace sec covered : Nat}
    {fresh : Bool} {delta : Int}
    (h : finalize s e now close grace sec covered fresh delta = some t) :
    e = s.epoch ∧ close ≤ now ∧ t.epoch = e + 1 ∧
    ((4 * sec ≤ 5 * covered ∧ fresh = true ∧ t.ticks = s.ticks + delta) ∨
     ((5 * covered < 4 * sec ∨ fresh = false) ∧ close + grace ≤ now ∧ t.ticks = s.ticks)) := by
  unfold finalize at h
  split at h
  · contradiction
  · split at h
    · cases h; simp_all
    · split at h
      · contradiction
      · cases h
        cases fresh <;> simp_all <;> omega

theorem noReplay {s t : Index} {e now close grace sec covered : Nat}
    {fresh : Bool} {delta : Int}
    (h : finalize s e now close grace sec covered fresh delta = some t)
    (now' close' grace' sec' covered' : Nat) (fresh' : Bool) (delta' : Int) :
    finalize t e now' close' grace' sec' covered' fresh' delta' = none := by
  have := (committed h).2.2.1
  simp [finalize, this]

theorem hourly (seconds : Nat) : 4 * 3600 ≤ 5 * seconds ↔ 2880 ≤ seconds := by omega

def change (q index delta : Int) := q * index - q * (index + delta)

theorem commonDelta (lots : List Int) (index delta : Int) :
    (lots.map (fun q => change q index delta)).sum = -(lots.sum * delta) := by
  induction lots with
  | nil => simp
  | cons x xs ih =>
    simp only [List.map_cons, List.sum_cons, ih]
    simp only [change, Int.add_mul, Int.mul_add]
    omega

theorem conserved (lots : List Int) (index delta : Int) (net : lots.sum = 0) :
    (lots.map (fun q => change q index delta)).sum = 0 := by
  rw [commonDelta, net]
  simp

/-- Each pair is a current net claim and whether its market is pending. -/
def withheld : List (Int × Bool) → Int
  | [] => 0
  | (x, pending) :: xs => (if pending then max x 0 else 0) + withheld xs

theorem discountOnlyGains (xs : List (Int × Bool)) :
    0 ≤ withheld xs ∧ withheld xs ≤ (xs.map (fun p => max p.1 0)).sum := by
  induction xs with
  | nil => simp [withheld]
  | cons p xs ih =>
    obtain ⟨x, flag⟩ := p
    cases flag <;> simp [withheld] <;> omega

def stress (normal lost rho : Int) := normal - lost * 10000 + lost * rho

theorem stressRange (normal : Int) (xs : List (Int × Bool)) (a b : Int)
    (lo : 0 ≤ a) (order : a ≤ b) (hi : b ≤ 10000) :
    let w := withheld xs
    normal - w * 10000 ≤ stress normal w a ∧
    stress normal w a ≤ stress normal w b ∧ stress normal w b ≤ normal ∧
    stress normal w 10000 = normal := by
  have hw := (discountOnlyGains xs).1
  have left := Int.mul_le_mul_of_nonneg_left lo hw
  have mid := Int.mul_le_mul_of_nonneg_left order hw
  have right := Int.mul_le_mul_of_nonneg_left hi hw
  simp only [stress, Int.mul_zero] at *
  omega

end Rivalt.Funding
