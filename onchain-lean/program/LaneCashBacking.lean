import LaneCashMove

namespace Program.LaneCashBacking
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndCredit (Ledger limit total unit)
open LaneCashDebt (used charge dust)
open LaneCashMove (Funds release units)
open LaneCashHealth (Policy)
open Portfolio (Row due)

structure Allocation where
  ledger : Ledger
  pool : Nat
  surplus : Nat
  sequence : Nat

/-- The resource credit selects both witnesses.
 Even a fraction-only credit consumes both sequences. -/
def space (a : Allocation) (d f : Nat) :=
  total a.ledger ≤ limit && charge d f ≤ a.ledger.active &&
    a.pool + d < 2^128 && a.surplus + dust d f < 2^128 &&
    a.sequence + 1 < 2^64 && a.ledger.sequence + 1 < 2^64

def post (a : Allocation) (d k z : Nat) : Allocation :=
  { ledger := {a.ledger with
        active := a.ledger.active - k
        settlement := a.ledger.settlement + k,sequence := a.ledger.sequence+1}
    pool := a.pool+d
    surplus := a.surplus + z
    sequence := a.sequence+1 }

def apply (a : Allocation) (d f : Nat) := post a d (charge d f) (dust d f)

def credit (a : Allocation) (d f : Nat) : Option Allocation :=
  if d = 0 then some a else if space a d f then some (apply a d f) else none

variable {a b : Allocation} {d f n : Nat}

theorem decision : credit a d f = some b ↔
    (d = 0 ∧ b = a) ∨ (0 < d ∧ space a d f ∧ b = apply a d f) := by
  unfold credit
  split <;> try split
  all_goals simp only [Option.some.injEq,reduceCtorEq]; grind

theorem before (room : space a d f) : charge d f ≤ a.ledger.active := by
  simp only [space,Bool.and_eq_true,decide_eq_true_eq] at room
  exact room.1.1.1.1.2

theorem reclass (u v w k : Nat) (h : k ≤ u) : u-k+v+(w+k) = u+v+w := by omega

theorem paid {k z : Nat} (pos : 0 < d) (le : k ≤ a.ledger.active) (eq : b = post a d k z) :
    total b.ledger = total a.ledger ∧ b.ledger.fees = a.ledger.fees ∧
    b.ledger.active + k = a.ledger.active ∧
    b.ledger.settlement = a.ledger.settlement + k ∧
    b.pool = a.pool+d ∧ b.surplus = a.surplus + z ∧
    b.sequence = a.sequence + (if d = 0 then 0 else 1) ∧
    b.ledger.sequence = a.ledger.sequence + (if d = 0 then 0 else 1) := by
  subst b
  have step : (if d = 0 then 0 else 1 : Nat) = 1 := by simp [Nat.ne_of_gt pos]
  rw [step]
  exact ⟨reclass a.ledger.active a.ledger.fees a.ledger.settlement k le,rfl,Nat.sub_add_cancel le,rfl,rfl,rfl,rfl,rfl⟩

theorem journal (ok : credit a d f = some b) :
    total b.ledger = total a.ledger ∧ b.ledger.fees = a.ledger.fees ∧
    b.ledger.active + charge d f = a.ledger.active ∧
    b.ledger.settlement = a.ledger.settlement + charge d f ∧
    b.pool = a.pool+d ∧ b.surplus = a.surplus + dust d f ∧
    b.sequence = a.sequence + (if d = 0 then 0 else 1) ∧
    b.ledger.sequence = a.ledger.sequence + (if d = 0 then 0 else 1) := by
  rcases decision.mp ok with ⟨rfl,rfl⟩|⟨pos,room,rfl⟩
  · have z := (LaneCashDebt.covered 0 f).mpr ⟨by decide,Nat.zero_le _⟩
    have k := (LaneCashDebt.allocation 0 f).2.2.mpr (by simp)
    rw [z,k,ite_eq_left (rfl : (0:Nat) = 0)]
    simp only [Nat.add_zero,true_and]
  · exact paid pos (before room) rfl

theorem balanced {m y : Funds} {x : Row} {p : Policy}
    (h : release m n x p = some y) (ok : credit a (due x).toNat m.fraction = some b) :
    units y + b.pool + b.surplus = units m + a.pool + a.surplus ∧
    total b.ledger = total a.ledger ∧
    b.ledger.settlement * unit + used (due x).toNat m.fraction + a.pool + a.surplus =
      a.ledger.settlement * unit + b.pool + b.surplus := by
  obtain ⟨_,_,_,_,books,_⟩ := LaneCashMove.conserved h
  obtain ⟨same,_,_,settled,pool,extra,_⟩ := journal ok
  have debit := (LaneCashDebt.allocation (due x).toNat m.fraction).1
  refine ⟨?_,same,?_⟩
  · rw [pool,extra,← books]
    ac_rfl
  · rw [settled,pool,extra,Nat.add_mul,Nat.add_assoc (a.ledger.settlement * unit) _ (used _ _),debit]
    ac_rfl

theorem fractionOnly (h : credit a d f = some b) (pos : 0 < d)
    (small : d < unit) (enough : d ≤ f) :
    b.ledger.active = a.ledger.active ∧ b.ledger.settlement = a.ledger.settlement ∧
    b.pool = a.pool+d ∧ b.surplus = a.surplus ∧ b.sequence = a.sequence+1 ∧
    b.ledger.sequence = a.ledger.sequence+1 := by
  have zero := (LaneCashDebt.covered d f).mpr ⟨small,enough⟩
  have clear := (LaneCashDebt.allocation d f).2.2.mpr (Nat.le_trans (Nat.mod_le d unit) enough)
  obtain ⟨_,_,left,right,pool,extra,shard,ledger⟩ := journal h
  simp only [zero,clear,Nat.add_zero,Nat.ne_of_gt pos,ite_false] at left right extra shard ledger
  exact ⟨left,right,pool,extra,shard,ledger⟩

end Program.LaneCashBacking
