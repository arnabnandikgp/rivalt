import LaneEndCredit

namespace Program.LaneEndMoney
open Venue Wire CashAccounts CashWire
open LaneEndCredit

structure Money where
  root : Nat
  lane : Nat
  fraction : Nat
  prior : Nat
  residualSeq : Nat
  ledger : Ledger
  deriving DecidableEq

def credit (m : Money) := if m.fraction = 0 then 0 else carry m.prior m.fraction
def rest (m : Money) := if m.fraction = 0 then m.prior else retained m.prior m.fraction

def ready (m : Money) : Bool :=
  (m.fraction == 0 || (m.prior < unit && m.residualSeq+1 < 2^64)) &&
  ((m.lane == 0 && credit m == 0) || m.root+m.lane+credit m ≤ limit)

def changed (m : Money) (l : Ledger) : Money :=
  ⟨m.root+m.lane+credit m,0,0,rest m,
    m.residualSeq + (if m.fraction = 0 then 0 else 1),l⟩

def release (m : Money) : Option Money := do
  guard (ready m)
  let l ← pay m.ledger (credit m)
  return changed m l

def funded (m : Money) := unit*(m.root+m.lane)+m.prior+m.fraction

variable {m next : Money}

theorem decision : release m = some next ↔ ready m ∧
    ∃ l, pay m.ledger (credit m) = some l ∧ changed m l = next := by
  simp [release,guard,Option.bind_eq_some_iff]

theorem refusal : release m = none ↔ ready m = false ∨ pay m.ledger (credit m) = none := by
  cases r : ready m <;> cases p : pay m.ledger (credit m) <;> simp [release,guard,r,p]

theorem exactUnits (m : Money) : unit*credit m + rest m = m.prior+m.fraction := by
  by_cases no : m.fraction = 0
  · simp [rest,credit,no]
  · simpa [credit,rest,no] using (LaneEndCredit.split m.prior m.fraction).1

theorem conserved (ok : release m = some next) :
    funded next = funded m ∧ next.root = m.root+m.lane+credit m ∧
    next.lane = 0 ∧ next.fraction = 0 ∧ next.prior = rest m ∧
    total next.ledger = total m.ledger ∧ next.ledger.active = m.ledger.active+credit m ∧
    next.ledger.settlement+credit m = m.ledger.settlement ∧ next.ledger.fees = m.ledger.fees := by
  obtain ⟨_,l,paid,rfl⟩ := decision.mp ok
  obtain ⟨same,fees,active,settled,_⟩ := LaneEndCredit.conserved paid
  refine ⟨?_,rfl,rfl,rfl,rfl,same,active,settled,fees⟩
  simp only [funded,changed,Nat.add_zero,Nat.mul_add]
  have := exactUnits m
  omega

theorem normalization (ok : release m = some next) :
    (m.fraction = 0 → next.prior = m.prior ∧ next.residualSeq = m.residualSeq) ∧
    (0 < m.fraction → next.prior < unit ∧ next.residualSeq = m.residualSeq+1 ∧
      next.residualSeq < 2^64) ∧
    (credit m = 0 → next.ledger = m.ledger) ∧
    (m.root ≤ limit → next.root ≤ limit) := by
  obtain ⟨r,l,paid,rfl⟩ := decision.mp ok
  simp only [ready,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq] at r
  refine ⟨?_,?_,?_,?_⟩
  · intro z;simp [changed,rest,z]
  · intro pos
    have nz := Nat.ne_of_gt pos
    have seq := (r.1.resolve_left nz).2
    simpa [changed,rest,nz,seq] using (LaneEndCredit.split m.prior m.fraction).2
  · intro z
    rw [z] at paid
    exact (Option.some.inj (show some m.ledger = some l from paid)).symm
  · intro old
    change m.root + m.lane + credit m ≤ limit
    rcases r.2 with ⟨a,b⟩|hh
    · rw [a,b];exact old
    exact hh

end Program.LaneEndMoney
