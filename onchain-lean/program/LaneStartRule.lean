import LaneEndWire
import ProducerAliases

namespace Program.LaneStartRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneEndRule (State settle)
open LaneEndCredit (limit Ledger)

structure Capital where
  root : Nat
  children : Nat
  marginSeq : Nat
  assigned : Nat
  maximum : Nat
  budgetSeq : Nat

structure Terms where
  amount : Nat
  lots : Nat

/-- The budget caps assigned lots across all lanes. The funded debit
is a separate check. Existing claims are never inputs to either check. -/
def Allowed (x : Capital) (q : Terms) : Prop :=
  0 < q.lots ∧ q.lots ≤ 100000000 ∧ x.assigned + q.lots < 2^64 ∧
  x.assigned + q.lots ≤ x.maximum ∧ x.budgetSeq + 1 < 2^64 ∧
  0 < q.amount ∧ q.amount ≤ x.root ∧ x.root ≤ limit ∧
  x.children + 1 < 2^16 ∧ x.marginSeq + 1 < 2^64

def available (x : Capital) (q : Terms) :=
  decide (q.lots ≠ 0 ∧ q.lots ≤ 100000000 ∧ x.assigned + q.lots ≤ min x.maximum (2^64-1) ∧
    x.budgetSeq < 2^64-1 ∧ q.amount ≠ 0 ∧ q.amount ≤ x.root ∧ x.root ≤ limit ∧
    x.children < 2^16-1 ∧ x.marginSeq < 2^64-1)

def initial (x : Capital) (q : Terms) (session shard prior seq : Nat) (l : Ledger) : State :=
  {active := 1, closed := false, session, reservedBase := 0, lots := 0, basis := 0,
    checkpoint := 0, trading := 0, funding := 0, reservedCash := 0, orders := 0, shard,
    assigned := x.assigned + q.lots, baseLimit := q.lots, budgetSeq := x.budgetSeq+1,
    children := x.children+1, generation := 1, marginSeq := x.marginSeq+1, depthEpoch := 1,
    laneSeq := 1, money := ⟨x.root-q.amount,q.amount,0,prior,seq,l⟩}

def allocate (x : Capital) (q : Terms) (session shard prior seq : Nat) (l : Ledger) :=
  if available x q then some (initial x q session shard prior seq l) else none

variable {x : Capital} {q : Terms} {session shard prior seq : Nat} {l : Ledger} {y z : State}

theorem eligible : available x q = true ↔ Allowed x q := by
  rw [available,decide_eq_true_eq,Allowed]
  omega

theorem decision : allocate x q session shard prior seq l = some y ↔
    Allowed x q ∧ initial x q session shard prior seq l = y := by
  simp [allocate,eligible]

theorem refused : allocate x q session shard prior seq l = none ↔ ¬Allowed x q := by
  simp [allocate,eligible]

theorem cash (hit : allocate x q session shard prior seq l = some y) :
    y.money.root + y.money.lane = x.root ∧ y.money.lane = q.amount ∧
    0 < y.money.lane ∧ y.money.lane ≤ limit ∧ y.money.root ≤ limit ∧
    y.money.fraction = 0 ∧ y.money.prior = prior ∧ y.money.residualSeq = seq ∧ y.money.ledger = l := by
  obtain ⟨ok,rfl⟩ := decision.mp hit
  unfold Allowed at ok
  simp [initial]
  omega

theorem capacity (hit : allocate x q session shard prior seq l = some y) :
    y.assigned = x.assigned + y.baseLimit ∧ y.assigned ≤ x.maximum ∧
    y.baseLimit = q.lots ∧ 0 < y.baseLimit ∧ y.baseLimit ≤ 100000000 ∧
    y.assigned < 2^64 ∧ y.budgetSeq = x.budgetSeq+1 ∧ y.budgetSeq < 2^64 ∧
    y.marginSeq = x.marginSeq+1 ∧ y.marginSeq < 2^64 ∧
    y.children = x.children+1 ∧ y.children < 2^16 := by
  obtain ⟨ok,rfl⟩ := decision.mp hit
  unfold Allowed at ok
  simp [initial]
  omega

theorem empty (hit : allocate x q session shard prior seq l = some y) :
    y.active = 1 ∧ y.closed = false ∧ y.generation = 1 ∧ y.depthEpoch = 1 ∧ y.laneSeq = 1 ∧
    y.lots = 0 ∧ y.basis = 0 ∧ y.checkpoint = 0 ∧ y.trading = 0 ∧ y.funding = 0 ∧
    y.reservedCash = 0 ∧ y.reservedBase = 0 ∧ y.orders = 0 ∧ y.session = session ∧
    settle y true = none := by
  obtain ⟨_,rfl⟩ := decision.mp hit
  simp [initial,LaneEndRule.settle,LaneEndRule.withdrawable,guard]

end Program.LaneStartRule
