import LaneCashHealth

namespace Program.LaneCashMove
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashDebt (used charge dust)
open LaneCashHealth (Policy admits funded)
open LaneEndCredit (unit limit)
open Portfolio (Row due valid settled)

structure Funds where
  free : Nat
  cash : Nat
  fraction : Nat
  deriving DecidableEq

def units (m : Funds) := (m.free + m.cash) * unit + m.fraction

def deposit (m : Funds) (n : Nat) : Option Funds := do
  guard (0 < n && n ≤ m.free && m.free ≤ limit && funded (m.cash + n) m.fraction)
  return ⟨m.free - n,m.cash + n,m.fraction⟩

def post (m : Funds) (d n : Nat) : Funds :=
  ⟨m.free + n,m.cash - charge d m.fraction - n,m.fraction - used d m.fraction⟩

def ready (m : Funds) (n : Nat) (x : Row) (p : Policy) : Bool :=
  let d := (due x).toNat
  let out := post m d n
  0 < n && x.leg.q.natAbs + p.reservedBase ≤ p.baseLimit &&
    funded m.cash m.fraction && valid x &&
    charge d m.fraction + n ≤ m.cash && m.free + n ≤ limit &&
    admits x p out.cash out.fraction

def release (m : Funds) (n : Nat) (x : Row) (p : Policy) : Option Funds :=
  if ready m n x p then some (post m (due x).toNat n) else none

variable {m y : Funds} {n d : Nat} {x : Row} {p : Policy}

theorem incoming : deposit m n = some y ↔
    0 < n ∧ n ≤ m.free ∧ m.free ≤ limit ∧ funded (m.cash+n) m.fraction ∧
      y = ⟨m.free - n,m.cash+n,m.fraction⟩ := by
  simp [deposit,guard,Option.bind_eq_some_iff,and_assoc]
  grind

theorem preserved (ok : deposit m n = some y) :
    units y = units m ∧ y.free + n = m.free ∧ y.cash = m.cash+n ∧
    y.fraction = m.fraction ∧ funded y.cash y.fraction ∧ y.free ≤ limit := by
  obtain ⟨_,le,cap,back,rfl⟩ := incoming.mp ok
  simp only [units,unit]
  exact ⟨by omega,by omega,trivial,trivial,back,by omega⟩

theorem outgoing : release m n x p = some y ↔
    0 < n ∧ x.leg.q.natAbs + p.reservedBase ≤ p.baseLimit ∧
    funded m.cash m.fraction ∧ valid x ∧
    charge (due x).toNat m.fraction + n ≤ m.cash ∧ m.free + n ≤ limit ∧
    admits x p y.cash y.fraction ∧ y = post m (due x).toNat n := by
  simp only [release,ready,Bool.and_eq_true,decide_eq_true_eq]
  split
  · simp only [Option.some.injEq]
    grind
  · simp only [reduceCtorEq]
    grind

theorem paid (available : charge d m.fraction + n ≤ m.cash) :
    let a := post m d n
    a.cash + n + charge d m.fraction = m.cash ∧
    a.fraction + used d m.fraction = m.fraction ∧
    units a + d + dust d m.fraction = units m := by
  have usedBound := (LaneCashDebt.limits d m.fraction).2.1
  have account := (LaneCashDebt.allocation d m.fraction).1
  simp only [post,units,unit] at account ⊢
  omega

theorem conserved (ok : release m n x p = some y) :
    let debt := (due x).toNat
    y.free = m.free + n ∧ y.free ≤ limit ∧
    y.cash + n + charge debt m.fraction = m.cash ∧
    y.fraction + used debt m.fraction = m.fraction ∧
    units y + debt + dust debt m.fraction = units m ∧
    p.reservedCash + LaneCashHealth.normal x + LaneCashHealth.stress x p ≤ y.cash := by
  obtain ⟨_,_,_,_,available,cap,healthy,rfl⟩ := outgoing.mp ok
  obtain ⟨cash,frac,books⟩ := paid available
  exact ⟨rfl,cap,cash,frac,books,LaneCashHealth.reservations healthy⟩

theorem refused : release m n x p = none ↔ ready m n x p = false := by
  simp [release]

end Program.LaneCashMove
