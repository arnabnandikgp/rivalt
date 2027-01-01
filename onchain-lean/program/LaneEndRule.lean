import LaneEndMoney

namespace Program.LaneEndRule
open Venue Wire CashAccounts CashWire
open LaneEndMoney (Money)

/- Quantities, checkpoint and basis are signed values. Positive
trading and funding balances are claims, never funded cash. -/
structure State where
  active : Nat
  closed : Bool
  session : Nat
  reservedBase : Nat
  lots : Int
  basis : Int
  checkpoint : Int
  trading : Int
  funding : Int
  reservedCash : Nat
  orders : Nat
  shard : Nat
  assigned : Nat
  baseLimit : Nat
  budgetSeq : Nat
  children : Nat
  generation : Nat
  marginSeq : Nat
  depthEpoch : Nat
  laneSeq : Nat
  money : Money

def flat (x : State) :=
  x.lots == 0 && x.basis == 0 && x.checkpoint == 0 && x.trading ≥ 0 && x.funding ≥ 0 &&
    x.reservedCash == 0 && x.orders == 0

def withdrawable (x : State) (keep : Bool) :=
  (x.active == 1 || x.active == 2) && !x.closed && x.session == 0 && x.reservedBase == 0 &&
    flat x && (x.money.fraction == 0 || x.shard == 0) &&
    if keep then
      (0 < x.trading || 0 < x.funding) &&
        (x.active == 1 || 0 < x.money.lane || 0 < x.money.fraction)
    else x.trading == 0 && x.funding == 0

def room (x : State) (keep : Bool) :=
  (x.active != 1 || (x.baseLimit ≤ x.assigned && x.budgetSeq+1 < 2^64)) &&
  (keep || (0 < x.children && x.generation+1 < 2^64)) &&
  x.marginSeq+1 < 2^64 && x.depthEpoch+1 < 2^64 && x.laneSeq+1 < 2^64

def returned (x : State) := if x.active = 1 then x.baseLimit else 0

def changed (x : State) (keep : Bool) (m : Money) :=
  {x with active := if keep then 2 else 0
          closed := !keep
          assigned := x.assigned - returned x
          baseLimit := if keep then 0 else x.baseLimit
          budgetSeq := x.budgetSeq + (if x.active = 1 then 1 else 0)
          children := if keep then x.children else x.children-1
          generation := if keep then x.generation else x.generation+1
          marginSeq := x.marginSeq+1
          depthEpoch := x.depthEpoch+1
          laneSeq := x.laneSeq+1
          money := m}

def settle (x : State) (keep : Bool) : Option State := do
  guard (withdrawable x keep)
  let m ← LaneEndMoney.release x.money
  guard (room x keep)
  return changed x keep m

variable {x y : State} {keep : Bool}

theorem decision : settle x keep = some y ↔
    withdrawable x keep ∧ room x keep ∧
    ∃ m, LaneEndMoney.release x.money = some m ∧ changed x keep m = y := by
  simp [settle,guard,Option.bind_eq_some_iff]
  grind

theorem refused : settle x keep = none ↔
    withdrawable x keep = false ∨ LaneEndMoney.release x.money = none ∨ room x keep = false := by
  cases a : withdrawable x keep <;> cases b : LaneEndMoney.release x.money <;>
    cases c : room x keep <;> simp [settle,guard,a,b,c]

theorem eligible (ok : settle x keep = some y) :
    (x.active = 1 ∨ x.active = 2) ∧ x.closed = false ∧ x.session = 0 ∧ x.reservedBase = 0 ∧
    x.lots = 0 ∧ x.basis = 0 ∧ x.checkpoint = 0 ∧ x.trading ≥ 0 ∧ x.funding ≥ 0 ∧
    x.reservedCash = 0 ∧ x.orders = 0 ∧ (x.money.fraction = 0 ∨ x.shard = 0) ∧
    (if keep then (0 < x.trading ∨ 0 < x.funding) ∧
      (x.active = 1 ∨ 0 < x.money.lane ∨ 0 < x.money.fraction)
     else x.trading = 0 ∧ x.funding = 0) := by
  have h := (decision.mp ok).1
  cases keep <;> simpa [withdrawable,flat,and_assoc,or_assoc] using h

theorem checked (ok : settle x keep = some y) :
    (x.active = 1 → x.baseLimit ≤ x.assigned ∧ y.budgetSeq < 2^64) ∧
    (keep = false → 0 < x.children ∧ y.generation < 2^64) ∧
    y.marginSeq = x.marginSeq+1 ∧ y.marginSeq < 2^64 ∧ y.depthEpoch = x.depthEpoch+1 ∧
    y.depthEpoch < 2^64 ∧ y.laneSeq = x.laneSeq+1 ∧ y.laneSeq < 2^64 := by
  obtain ⟨_,r,m,_,rfl⟩ := decision.mp ok
  simp only [room,Bool.and_eq_true,Bool.or_eq_true,bne_iff_ne,decide_eq_true_eq] at r
  refine ⟨?_,?_,rfl,r.1.1.2,rfl,r.1.2,rfl,r.2⟩
  · intro active
    simpa only [changed,active,ite_true] using r.1.1.1.1.resolve_left (not_not_intro active)
  · intro close
    subst keep
    simpa only [changed,Bool.false_eq_true,ite_false] using
      r.1.1.1.2.resolve_left (by decide)

end Program.LaneEndRule
