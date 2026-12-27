import Rivalt.Funding
import Venue.Observation

/-! Reporter-trusted funding in index ticks. Division of signed products is
towards zero. Do not lose the sign of the discarded fraction. -/
namespace Venue.Epoch

abbrev scale : Int := 10^21
abbrev limit : Nat := 10^15

structure Quotient where
  ticks : Int
  remainder : Int
  denominator : Nat

def divide (x : Int) (d : Nat) : Quotient :=
  ⟨x.tdiv d, x.tmod d, d⟩

theorem exactFraction (x : Int) (d : Nat) (positive : 0 < d) :
    let q := divide x d
    (q.denominator : Int) * q.ticks + q.remainder = x ∧ q.remainder.natAbs < q.denominator := by
  simp only [divide,Int.tmod_def]
  constructor
  · omega
  · rw [← Int.tmod_def,Int.natAbs_tmod,Int.natAbs_natCast]
    exact Nat.mod_lt _ positive

structure Depth where
  target : Nat
  price : Nat
  deviation : Nat
  lots : Nat
  bids : Nat
  asks : Nat
  buy : Nat
  sell : Nat

def enough (x : Depth) : Bool :=
  0 < x.target && x.target ≤ limit && 0 < x.price && x.price ≤ limit &&
    x.lots == (x.target * 1000000 + x.price - 1) / x.price &&
    0 < x.lots && x.lots ≤ 100000000 && x.lots ≤ x.bids && x.bids ≤ 200000000 &&
    x.lots ≤ x.asks && x.asks ≤ 200000000

theorem lotsMinimal {x : Depth} (h : enough x) :
    x.target*1000000 ≤ x.lots*x.price ∧ (x.lots-1)*x.price < x.target*1000000 := by
  simp only [enough,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq] at h
  have hp : 0 < x.price := by grind
  have he : x.lots = (x.target*1000000 + x.price - 1) / x.price := by grind
  have lo := (Nat.le_div_iff_mul_le hp).mp (Nat.le_of_eq he)
  have hi := (Nat.div_lt_iff_lt_mul hp).mp (show (x.target*1000000 + x.price - 1) / x.price < x.lots+1 by omega)
  rw [Nat.add_mul,Nat.one_mul] at hi
  rw [Nat.sub_mul,Nat.one_mul]
  omega

def premium (x : Depth) : Option Quotient := do
  guard (enough x)
  let mid := x.price * x.lots
  let bid := x.sell * 1000000
  let ask := x.buy * 1000000
  let cap := x.deviation * mid
  guard (x.deviation ≤ 10000 && x.lots ≤ bid && bid ≤ ask && ask ≤ limit * x.lots &&
    (bid - mid + (mid - bid))*10000 ≤ cap && (ask - mid + (mid - ask))*10000 ≤ cap)
  let distance := ((bid - mid : Nat) : Int) - ((mid - ask : Nat) : Int)
  return divide (distance * scale) mid

structure Schedule where
  seconds : Nat
  hold : Nat
  grace : Nat
  cap : Nat

def schedule (short : Bool) (cap : Nat) : Schedule :=
  if short then ⟨60,10,10,cap⟩ else ⟨3600,60,120,cap⟩

structure Acc where
  seq : UInt64
  accepted : Int
  rate : Int
  integral : Int
  covered : Nat

def through (cfg : Schedule) (start now : Int) (a : Acc) : Option (Int × Nat) := do
  if a.seq == 0 then
    guard (a.covered == 0 && a.integral == 0)
    return (0,0)
  let elapsed := (now-a.accepted).toNat
  let dt := min elapsed cfg.hold
  guard (start ≤ a.accepted && a.accepted ≤ now && elapsed < 2^32 &&
    a.rate.natAbs ≤ 10^21 && a.integral.natAbs ≤ 10^21*a.covered && a.covered+dt ≤ cfg.seconds)
  return (a.integral + a.rate * dt, a.covered + dt)

theorem segment {cfg : Schedule} {start now integral : Int} {a : Acc} {covered : Nat}
    (prev : a.seq ≠ 0) (h : through cfg start now a = some (integral,covered)) :
    let dt := min (now-a.accepted).toNat cfg.hold
    start ≤ a.accepted ∧ a.accepted ≤ now ∧ covered = a.covered + dt ∧
      covered ≤ cfg.seconds ∧ integral = a.integral + a.rate * dt := by
  simp [through,prev,guard,Option.bind_eq_some_iff] at h
  grind

def increment (cfg : Schedule) (price : Nat) (integral : Int) (covered : Nat) : Quotient :=
  let hourly := 8*covered*10^21
  let cap := integral.natAbs*10000 > cfg.cap*hourly
  let den := if cap then 10000 else hourly
  let num := if cap then integral.sign * cfg.cap else integral
  divide (num * price * 1000000 * cfg.seconds) (den*3600)

theorem clipped {cfg : Schedule} {price covered : Nat} {integral : Int}
    (h : integral.natAbs*10000 > cfg.cap*(8*covered*10^21)) :
    let q := increment cfg price integral covered
    (q.denominator : Int) * q.ticks + q.remainder = integral.sign * cfg.cap * price * 1000000 * cfg.seconds ∧
      q.remainder.natAbs < 36000000 := by
  simp only [increment,h,ite_true]
  exact exactFraction _ _ (by decide)

structure Decision where
  index : Rivalt.Funding.Index
  reason : UInt8
  increment : Quotient

def settle (s : Rivalt.Funding.Index) (cfg : Schedule) (epoch now stop price : Nat)
    (integral : Int) (covered : Nat) (fresh : Bool) : Option Decision := do
  let q := increment cfg price integral covered
  let next ← Rivalt.Funding.finalize s epoch now stop cfg.grace cfg.seconds covered fresh q.ticks
  let reason : UInt8 := if 5*covered < 4*cfg.seconds then 1 else if fresh then 0 else 2
  return ⟨next,reason,if reason == 0 then q else ⟨0,0,1⟩⟩

theorem advances {s : Rivalt.Funding.Index} {cfg : Schedule} {epoch now stop price covered : Nat}
    {integral : Int} {fresh : Bool} {o : Decision}
    (h : settle s cfg epoch now stop price integral covered fresh = some o) :
    epoch = s.epoch ∧ stop ≤ now ∧ o.index.epoch = epoch+1 ∧
    o.index.ticks = s.ticks + o.increment.ticks ∧
    ((4*cfg.seconds ≤ 5*covered ∧ fresh ∧ o.reason = 0) ∨
     (stop + cfg.grace ≤ now ∧ o.increment.ticks = 0 ∧
       ((5*covered < 4*cfg.seconds ∧ o.reason = 1) ∨
         (4*cfg.seconds ≤ 5*covered ∧ fresh = false ∧ o.reason = 2)))) := by
  simp [settle,Option.bind_eq_some_iff] at h
  obtain ⟨_,h,rfl⟩ := h
  have h' := Rivalt.Funding.committed h
  cases fresh <;> by_cases hx : 5*covered < 4*cfg.seconds <;> simp [hx] at h' ⊢ <;> grind

end Venue.Epoch
