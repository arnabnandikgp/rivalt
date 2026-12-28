import FundReason

namespace Program.FundClip
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire

/-! The event encodes the unreduced fraction. Equality at the clipping
threshold must keep the original denominator, including zero cap. -/
structure Terms where
  cfg : Schedule
  covered : Nat
  price : Nat
  integral : Int

def hourly (z : Terms) := 10^21 * (8*z.covered)
def bound (z : Terms) := hourly z * z.cfg.cap
def scaled (z : Terms) := z.integral.natAbs * 10000
def clipped (z : Terms) := decide (bound z < scaled z)
def numerator (z : Terms) := if clipped z then z.cfg.cap else z.integral.natAbs
def rateDen (z : Terms) := if clipped z then 10000 else hourly z
def factor (z : Terms) := numerator z * z.cfg.seconds
def denominator (z : Terms) := rateDen z * 3600
def priceTicks (z : Terms) := z.price*1000000
def negative (z : Terms) := decide (z.integral < 0)
def result (z : Terms) := divide
  (if negative z then -(↑(priceTicks z * factor z) : Int) else ↑(priceTicks z * factor z)) (denominator z)

structure Valid (z : Terms) : Prop where
  period : z.cfg.seconds ≤ 3600
  positive : 0 < z.covered
  duration : z.covered ≤ z.cfg.seconds
  cap : z.cfg.cap ≤ 10000
  price : 0 < z.price
  maxPrice : z.price ≤ 10^15
  magnitude : z.integral.natAbs ≤ 10^21 * z.covered

variable {z : Terms}

theorem valid {f : Raw} {price : Nat} {y : Int × Nat} {start now : Int} {a : Acc}
    (cfg : FundConfig.Valid f) (ok : through (config f) start now a = some y)
    (coverage : 4*(config f).seconds ≤ 5*y.2) (pos : 0 < price) (max : price ≤ 10^15) :
    Valid ⟨config f,y.2,price,y.1⟩ := by
  have profile := (FundContext.profile f).2
  obtain ⟨mag,len⟩ := FundInterval.bound ok
  exact ⟨by change (config f).seconds ≤ _;omega,by change 0 < y.2;omega,len,cfg,pos,max,mag⟩

theorem test (z : Terms) :
    clipped z = true ↔ z.integral.natAbs*10000 > z.cfg.cap*(8*z.covered*10^21) := by
  rw [clipped,decide_eq_true_eq,bound,scaled,hourly,Nat.mul_comm _ z.cfg.cap,
    Nat.mul_comm (10^21) (8*z.covered)]

theorem sign (z : Terms) :
    (if negative z then -(numerator z : Int) else ↑(numerator z)) =
    (if clipped z then z.integral.sign * z.cfg.cap else z.integral) := by
  have pos : clipped z = true → 0 < z.integral.natAbs := by
    intro yes
    have := (test z).mp yes
    omega
  simp only [negative,decide_eq_true_eq,numerator]
  by_cases clip : clipped z = true
  · have := pos clip
    rw [ite_eq_left clip,ite_eq_left clip]
    split
    · next hn => rw [Int.sign_eq_neg_one_of_neg hn,Int.neg_mul,Int.one_mul]
    · rw [Int.sign_eq_one_of_pos (by omega),Int.one_mul]
  · rw [ite_eq_right clip,ite_eq_right clip]
    split <;> omega

theorem host (z : Terms) :
    result z = increment z.cfg z.price z.integral z.covered := by
  have s := sign z
  simp only [result,increment,← test,denominator,rateDen]
  rw [← s,show 8*z.covered*10^21 = hourly z by unfold hourly;rw [Nat.mul_comm]]
  unfold factor priceTicks
  simp only [Int.natCast_mul,show ((1000000:Nat):Int) = 1000000 by rfl]
  have mul (a b c d : Int) : a*b*(c*d) = c*a*b*d := by
    rw [← Int.mul_assoc,Int.mul_comm (a*b) c,← Int.mul_assoc]
  split
  · simp only [Int.neg_mul,mul]
  · rw [mul]

theorem limits (h : Valid z) :
    0 < hourly z ∧ hourly z < 2^128 ∧ bound z < 2^128 ∧ scaled z < 2^128 := by
  have hi := h.period
  have lo := h.positive
  have dur := h.duration
  have mag := h.magnitude
  have upper := Nat.mul_le_mul_left (hourly z) h.cap
  unfold bound scaled hourly
  unfold hourly at upper
  omega

theorem fits (h : Valid z) :
    0 < denominator z ∧ factor z ≤ denominator z ∧ denominator z < 2^126 ∧
    priceTicks z ≤ 10^21 := by
  have hi := h.period
  have lo := h.positive
  have dur := h.duration
  have mag := h.magnitude
  have price := h.maxPrice
  have cap := h.cap
  have upper := Nat.mul_le_mul_left (numerator z) hi
  unfold denominator factor rateDen priceTicks
  unfold numerator at *
  unfold hourly
  by_cases clip : clipped z = true
  · rw [ite_eq_left clip] at upper
    simp only [clip,ite_true]
    omega
  · rw [ite_eq_right clip] at upper
    simp only [ite_eq_right clip]
    omega

theorem bounded (h : Valid z) :
    (result z).ticks.natAbs ≤ 10^21 ∧ (result z).remainder.natAbs < (result z).denominator := by
  obtain ⟨positive,small,_,price⟩ := fits h
  unfold result
  refine ⟨?_,(exactFraction _ _ positive).2⟩
  have upper := Nat.mul_le_mul price small
  have lt : priceTicks z * factor z < (10^21+1)*denominator z := by rw [Nat.add_mul,Nat.one_mul];omega
  have bound := Nat.le_of_lt_succ ((Nat.div_lt_iff_lt_mul positive).mpr lt)
  split <;> simp only [divide,Int.natAbs_tdiv,Int.natAbs_neg,Int.natAbs_natCast] <;> exact bound

end Program.FundClip
