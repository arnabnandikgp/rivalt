import WideDivide
import Fund
import Venue.FundingWire

namespace Program.FundDepth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory Epoch

def mid (x : Depth) := x.price * x.lots
def bid (x : Depth) := x.sell * 1000000
def ask (x : Depth) := x.buy * 1000000
def cap (x : Depth) := x.deviation * mid x
def gap (a m : Nat) := a-m + (m-a)
def negative (x : Depth) := decide (ask x < mid x)
def distance (x : Depth) := if negative x then mid x - ask x else bid x - mid x

def Fields (x : Depth) :=
  0 < x.price ∧ x.price ≤ limit ∧ 0 < x.target ∧ x.target ≤ limit ∧
  0 < x.lots ∧ x.lots ≤ 100000000 ∧ x.lots ≤ x.bids ∧ x.bids ≤ 200000000 ∧
  x.lots ≤ x.asks ∧ x.asks ≤ 200000000 ∧ x.deviation ≤ 10000

def Minimal (x : Depth) :=
  x.target * 1000000 ≤ mid x ∧ x.price * (x.lots-1) < x.target * 1000000

def Ordered (x : Depth) :=
  x.lots ≤ bid x ∧ bid x ≤ ask x ∧ ask x ≤ limit * x.lots

def Within (x : Depth) :=
  gap (bid x) (mid x)*10000 ≤ cap x ∧ gap (ask x) (mid x)*10000 ≤ cap x

def Valid (x : Depth) := Fields x ∧ Minimal x ∧ Ordered x ∧ Within x

def result (x : Depth) : Quotient :=
  divide (if negative x then -(↑(10^21*distance x : Nat) : Int) else ↑(10^21*distance x : Nat)) (mid x)

variable {x : Depth}

theorem minimal (h : Fields x) :
    Minimal x ↔ x.lots = (x.target * 1000000 + x.price - 1) / x.price := by
  have pos := h.1
  have qty := h.2.2.2.2.1
  have goal : (x.lots ≤ (x.target*1000000+x.price-1)/x.price ↔
      x.lots*x.price ≤ x.target*1000000+x.price-1) := Nat.le_div_iff_mul_le pos
  have upper : ((x.target*1000000+x.price-1)/x.price < x.lots+1 ↔
      x.target*1000000+x.price-1 < (x.lots+1)*x.price) := Nat.div_lt_iff_lt_mul pos
  unfold Minimal mid
  rw [Nat.mul_sub,Nat.mul_one,Nat.mul_comm x.price x.lots]
  rw [Nat.add_mul,Nat.one_mul] at upper
  have positive : 0 < x.target*1000000 := Nat.mul_pos h.2.2.1 (by decide)
  constructor
  · intro hm
    exact Nat.le_antisymm (goal.mpr (by omega)) (Nat.le_of_lt_succ (upper.mpr (by omega)))
  · intro he
    have lo := goal.mp (Nat.le_of_eq he)
    have hi := upper.mp (by omega)
    omega

theorem equivalence (x : Depth) (p : Quotient) :
    premium x = some p ↔ Valid x ∧ result x = p := by
  simp [premium,Option.bind_eq_some_iff,guard,enough]
  by_cases h : Fields x
  · have spec := minimal h
    by_cases ord : bid x ≤ ask x
    case neg => unfold Valid Ordered bid ask at *;grind
    have scaleEq : result x = divide ((((bid x-mid x : Nat) : Int) - ((mid x-ask x : Nat) : Int)) * scale) (mid x) := by
      unfold result distance negative
      by_cases low : ask x < mid x
      · simp [low,Nat.sub_eq_zero_of_le (show bid x ≤ mid x by omega),scale,Int.mul_comm,Int.mul_neg]
      · simp [low,Nat.sub_eq_zero_of_le (show mid x ≤ ask x by omega),scale,Int.mul_comm]
    simp only [Valid,Fields,spec,Ordered,Within,gap,cap,scaleEq,mid,bid,ask]
    unfold Fields at h
    grind
  · unfold Valid Fields at *
    grind

theorem midBound (h : Fields x) :
    0 < mid x ∧ mid x ≤ 10^23 :=
  ⟨Nat.mul_pos h.1 h.2.2.2.2.1,Nat.le_trans (Nat.mul_le_mul h.2.1 h.2.2.2.2.2.1) (by decide)⟩

theorem quoteBounds (h : Fields x) (o : Ordered x) :
    bid x ≤ 10^23 ∧ ask x ≤ 10^23 := by
  have a : ask x ≤ 10^23 := Nat.le_trans o.2.2 (Nat.mul_le_mul_left limit h.2.2.2.2.2.1)
  exact ⟨Nat.le_trans o.2.1 a,a⟩

theorem capBound (h : Fields x) : cap x ≤ mid x * 10000 := by
  rw [cap,Nat.mul_comm]
  exact Nat.mul_le_mul_left _ h.2.2.2.2.2.2.2.2.2.2

theorem fits (h : Valid x) : 0 < mid x ∧ distance x ≤ mid x ∧ mid x < 2^126 := by
  have m := midBound h.1
  have bound := capBound h.1
  have d := h.2.2.2.1
  unfold gap at d
  simp only [distance,negative,decide_eq_true_eq]
  split <;> omega

end Program.FundDepth
