import Rivalt.Model

namespace Rivalt.Risk

structure Leg where
  q : Int
  basis : Int
  trading : Int
  funding : Int
  checkpoint : Int

def claim (l : Leg) (price index : Int) : Int :=
  l.q * price - l.basis + l.trading + l.funding + l.checkpoint - l.q * index

def key (l : Leg) (cash : Int) : Int :=
  l.basis - cash - l.trading - l.funding - l.checkpoint

def side (q : Int) : Int := if q < 0 then -1 else 1

def coordinate (sign price index mm : Int) : Int :=
  (10000 - sign * mm) * price - 10000 * index

def health (l : Leg) (cash price index mm : Int) : Int :=
  (cash + claim l price index) * 10000 - (l.q.natAbs : Int) * price * mm

theorem keyExact (l : Leg) (cash price index mm : Int) :
    l.q * coordinate (side l.q) price index mm - key l cash * 10000 =
    health l cash price index mm := by
  have mag : (l.q.natAbs : Int) = l.q * side l.q := by
    unfold side
    split <;> simp <;> omega
  unfold coordinate health claim key
  rw [mag]
  simp only [Int.mul_sub, Int.sub_mul, Int.add_mul, Int.mul_add,
    Int.mul_assoc, Int.mul_comm, Int.mul_left_comm]
  omega

theorem breach (l : Leg) (cash price index mm : Int) :
    health l cash price index mm ≤ 0 ↔
    l.q * coordinate (side l.q) price index mm ≤ key l cash * 10000 := by
  rw [← keyExact]
  omega

theorem signedFloor (w denominator : Int) (pos : 0 < denominator) :
    let t := w / denominator
    t * denominator ≤ w ∧ w < (t+1) * denominator ∧
    (t / 64) * 64 + t % 64 = t ∧ 0 ≤ t % 64 ∧ t % 64 < 64 := by
  have h := Int.ediv_add_emod w denominator
  have lo := Int.emod_nonneg w (by omega : denominator ≠ 0)
  have hi := Int.emod_lt_of_pos w pos
  simp only [Int.add_mul, Int.one_mul, Int.mul_comm denominator] at *
  omega

/-- Integer endpoint tests in classify_interval. Boundary requires a direct check. -/
theorem endpoints (x lower upper : Int) :
    (x / 10000 ≥ upper ↔ x ≥ upper * 10000) ∧
    (x / 10000 < lower ↔ x < lower * 10000) ∧
    ((x / 10000 < lower ∨ (x / 10000 = lower ∧ x % 10000 = 0)) ↔
      x ≤ lower * 10000) := by omega

/-- Exact category transfers and lazy index settlement leave the risk key unchanged. -/
def settle (l : Leg) (priceIndex paid : Int) : Leg :=
  { l with funding := l.funding + l.checkpoint - l.q * priceIndex,
           checkpoint := l.q * priceIndex, trading := l.trading - paid }

theorem settleExact (l : Leg) (cash price index mm paid : Int) :
    key (settle l index paid) (cash + paid) = key l cash ∧
    health (settle l index paid) (cash + paid) price index mm = health l cash price index mm := by
  simp only [← keyExact, key, settle]
  have e : l.basis - (cash + paid) - (l.trading - paid) -
      (l.funding + l.checkpoint - l.q * index) - l.q * index =
      l.basis - cash - l.trading - l.funding - l.checkpoint := by omega
  rw [e]
  exact ⟨rfl, rfl⟩

/-- Claims include flat legs. Reservations are expressed in the same unit as cash. -/
def losses : List Int → Int
  | [] => 0
  | x :: xs => min x 0 + losses xs

theorem fundingBound (claims : List Int) :
    losses claims ≤ 0 ∧ losses claims ≤ claims.sum := by
  induction claims with
  | nil => simp [losses]
  | cons x xs ih => simp only [losses, List.sum_cons]; omega

theorem withdrawBound (claims : List Int) (cash reserved initial amount : Int)
    (r : 0 ≤ reserved) (i : 0 ≤ initial)
    (allowed : initial + amount ≤ cash - reserved + losses claims) :
    amount ≤ cash - reserved ∧ initial ≤ cash - amount + claims.sum := by
  have := fundingBound claims
  omega

/-- Each active leg carries (virtual allocation, open surplus), both in BPS units.
The sum of allocations must include funded cash and every realized flat claim. -/
def virtualHealth (leg : Int × Int) : Int := leg.1 + leg.2

theorem virtualSum (legs : List (Int × Int)) :
    (legs.map virtualHealth).sum = (legs.map Prod.fst).sum + (legs.map Prod.snd).sum := by
  induction legs with
  | nil => rfl
  | cons x xs ih => simp only [List.map_cons, List.sum_cons, ih, virtualHealth]; omega

theorem positiveSum (xs : List (Int × Int)) (hp : ∀ x ∈ xs, 0 < virtualHealth x) :
    0 ≤ (xs.map virtualHealth).sum ∧ (xs ≠ [] → 0 < (xs.map virtualHealth).sum) := by
  induction xs with
  | nil => simp
  | cons x xs ih =>
    simp only [List.forall_mem_cons] at hp
    have h := (ih hp.2).1
    simp only [List.map_cons, List.sum_cons]
    omega

theorem crossCandidate (xs : List (Int × Int)) (active : xs ≠ []) (budget : Int)
    (allocated : (xs.map Prod.fst).sum = budget)
    (bad : budget + (xs.map Prod.snd).sum ≤ 0) :
    ∃ x ∈ xs, virtualHealth x ≤ 0 := by
  apply Classical.byContradiction
  intro hn
  have hp : ∀ x ∈ xs, 0 < virtualHealth x := by
    intro x hx
    by_cases h : virtualHealth x ≤ 0
    · exact (hn ⟨x, hx, h⟩).elim
    · omega
  have positive := (positiveSum xs hp).2 active
  rw [virtualSum, allocated] at positive
  omega

/-- Interval hypotheses encode lower ≤ signed key < upper without division.
The normalized key weight is w for longs and -w for shorts. -/
theorem interval (size weight lower upper x : Int) (pos : 0 < size)
    (lo : size * lower ≤ weight) (hi : weight < size * upper) :
    (x ≥ upper * 10000 → 0 < size * x - weight * 10000) ∧
    (x ≤ lower * 10000 → size * x - weight * 10000 ≤ 0) ∧
    (x < lower * 10000 → 0 < weight * 10000 - size * x) ∧
    (x ≥ upper * 10000 → weight * 10000 - size * x ≤ 0) := by
  have a : x ≥ upper * 10000 → weight * 10000 < size * x := by
    intro h
    have scaled := Int.mul_le_mul_of_nonneg_left h (Int.le_of_lt pos)
    rw [← Int.mul_assoc] at scaled
    omega
  refine ⟨fun h => by have := a h; omega, ?_, ?_, fun h => by have := a h; omega⟩
  · intro h
    have scaled := Int.mul_le_mul_of_nonneg_left h (Int.le_of_lt pos)
    rw [← Int.mul_assoc] at scaled
    omega
  · intro h
    have scaled := Int.mul_lt_mul_of_pos_left h pos
    rw [← Int.mul_assoc] at scaled
    omega

theorem aggregate (members : List (Int × Int)) (x : Int) :
    (members.map (fun p => p.1 * x - p.2 * 10000)).sum =
    (members.map Prod.fst).sum * x - (members.map Prod.snd).sum * 10000 := by
  induction members with
  | nil => simp
  | cons p xs ih =>
    simp only [List.map_cons, List.sum_cons, ih, Int.add_mul]
    omega

def prepared (l : Leg) (p i offset : Int) : Leg :=
  let loss := min (l.q * p - l.basis) 0
  { l with basis := l.basis + loss, trading := l.trading + loss - offset,
           funding := l.funding + l.checkpoint - l.q * i + offset, checkpoint := l.q * i }

theorem noOpenGain (l : Leg) (p i offset : Int) :
    let after := prepared l p i offset
    claim after p i = claim l p i ∧
    after.q * p - after.basis = max (l.q * p - l.basis) 0 ∧
    after.trading + after.funding ≤ l.trading + l.funding + l.checkpoint - l.q * i := by
  simp only [prepared, claim]
  omega

/-- Whatever the chosen closed slice, it appears in trading and basis
together. The fair rounding of the actual slice is a separate obligation. -/
def trade (l : Leg) (dq signed realized i : Int) : Leg :=
  ⟨l.q + dq, l.basis + signed + realized, l.trading + realized,
    l.funding + l.checkpoint - l.q * i, (l.q + dq) * i⟩

theorem matched (a b : Leg) (p i dq signed ra rb : Int) :
    let left := trade a dq signed ra i
    let right := trade b (-dq) (-signed) rb i
    left.q + right.q = a.q + b.q ∧
    claim left p i + claim right p i = claim a p i + claim b p i := by
  simp only [trade, claim, Int.add_mul, Int.neg_mul]
  omega

end Rivalt.Risk
