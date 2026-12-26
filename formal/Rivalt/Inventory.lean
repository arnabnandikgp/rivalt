import Rivalt.Funding

namespace Rivalt.Inventory
open Risk

def realized (signed basis size qty : Int) : Int :=
  let closed := min qty size
  (-signed * closed) / size + (-basis * closed) / qty

/-- For a reduction only the old basis can split. For a reversal only
the incoming gross can split. These bounds identify the unique floor
of the exact gain, including on negative and fractional gains. -/
theorem sliceFloor (s b n q : Int) (hn : 0 < n) (hq : 0 < q) :
    let r := realized s b n q
    let d := max q n
    let numerator := -s * q - b * n
    r * d ≤ numerator ∧ numerator < (r+1) * d := by
  by_cases h : q ≤ n
  · have t := signedFloor (-s * q) n hn
    simp only [realized, Int.min_eq_left h, Int.max_eq_right h,
      Int.mul_ediv_cancel _ (show q ≠ 0 by omega)]
    simp only [Int.add_mul, Int.one_mul, Int.neg_mul] at *
    omega
  · have h' : n ≤ q := by omega
    have t := signedFloor (-b * n) q hq
    simp only [realized, Int.min_eq_right h', Int.max_eq_left h',
      Int.mul_ediv_cancel _ (show n ≠ 0 by omega)]
    simp only [Int.add_mul, Int.one_mul, Int.neg_mul] at *
    omega

theorem markDelta (l : Leg) (dq signed r p i : Int) :
    claim (trade l dq signed r i) p i = claim l p i + dq * p - signed := by
  simp only [trade, claim, Int.add_mul]
  omega

def fill (q b dq gross i : Int) : Option (List Int) := do
  if dq = 0 ∨ gross < dq.natAbs then none else
    let s := side dq * gross
    let r := if q * dq < 0 then realized s b dq.natAbs q.natAbs else 0
    let l := trade ⟨q,b,0,0,0⟩ dq s r i
    some [l.q, l.basis, l.trading, l.funding, l.checkpoint]

/-- Whole-atom prices. The second market carries a flat realized claim. -/
def margin (q p i cash reserved flat : Int) : Option (List Int) :=
  if reserved > cash then none else
    let l : Leg := ⟨q, q * 100, 0, 0, 0⟩
    let equity := cash + claim l p i + flat
    let eligible := cash - reserved + min (claim l p i) 0 + min flat 0
    let im := ((q.natAbs : Int) * p + 9) / 10
    let surplus := health l (cash + flat) p i 500
    let tick := (key l cash * side q) / ((q.natAbs : Int) * 3)
    some [equity, surplus, eligible, im, if eligible ≥ im then 1 else 0,
          if surplus ≤ 0 then 1 else 0, health l cash p i 500, tick, tick / 64, tick % 64]

def parts (num den : Int) : Int × Int :=
  (side num * ((num.natAbs : Int) / den), side num * ((num.natAbs : Int) % den))

theorem signedRemainder (n d : Int) (hd : 0 < d) :
    let r := parts n d
    d * r.1 + r.2 = n ∧ -d < r.2 ∧ r.2 < d ∧
      (n < 0 → r.2 ≤ 0) ∧ (0 ≤ n → 0 ≤ r.2) := by
  have := Int.ediv_add_emod (n.natAbs : Int) d
  have := Int.emod_nonneg (n.natAbs : Int) (by omega : d ≠ 0)
  have := Int.emod_lt_of_pos (n.natAbs : Int) hd
  unfold parts side
  split <;> simp only [Int.neg_mul, Int.one_mul, Int.mul_neg] <;> omega

def epoch (expected now covered age rate cap p : Int) : Option (List Int) := do
  let den := 8 * covered * 10^21
  let clipped := (rate.natAbs : Int) * covered * 10000 > cap * den
  let n := if clipped then side rate * cap else rate * covered
  let d := if clipped then 10000 else den
  let (ticks, rem) := parts (p * 1000000 * n * 3600) (d * 3600)
  let idx ← Funding.finalize ⟨1,0⟩ expected.toNat now.toNat 3600 10 3600
    covered.toNat (decide (age ≤ 5)) ticks
  let kind := if covered < 2880 then 1 else if age > 5 then 2 else 0
  some [idx.epoch, idx.ticks, if kind = 0 then rem else 0,
        if kind = 0 then d * 3600 else 1, kind]

def replay : List Int → Option (List Int)
  | [0,q,b,d,g,i] => fill q b d g i
  | [1,q,p,i,c,r,f] => margin q p i c r f
  | [2,e,t,c,a,r,k,p] => epoch e t c a r k p
  | _ => none

end Rivalt.Inventory
