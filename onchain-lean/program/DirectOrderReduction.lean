import DirectOrder
import FillCheckRule
import TickIndex

namespace Program.DirectOrderReduction
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open DirectOrder (trim magnitude short)
variable {s : SvmState} {n q : Ptr}
variable {buy : Bool}

def Reduces (pos : Int) (buy : Bool) (qty : Nat) :=
  pos ≠ 0 ∧ (buy = true ↔ pos < 0) ∧ qty ≤ pos.natAbs

def after (pos : Int) (buy : Bool) (qty : Nat) :=
  if buy then pos + qty else pos - qty

theorem sign (q : Ptr) :
    (short q = true ↔ q.toBitVec.toInt < 0) ∧ (magnitude q).toNat = q.toBitVec.toInt.natAbs ∧
    (q ≠ 0 ↔ q.toBitVec.toInt ≠ 0) := by
  have h := TickIndex.decode q
  have z : q.toBitVec.toInt = TickIndex.lots q := by
    rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
    unfold TickIndex.lots
    split <;> split <;> omega
  have same : magnitude q = TickIndex.amount q := by
    simp only [magnitude,short,decide_eq_true_eq,TickIndex.amount,TickIndex.short,ge_iff_le]
  rw [z,same]
  refine ⟨?_,h.2,?_⟩
  · rw [short,decide_eq_true_eq]
    exact h.1
  · have := q.toNat_lt
    rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero,TickIndex.lots]
    split <;> omega

theorem checked :
    trim q buy n = true ↔ Reduces q.toBitVec.toInt buy n.toNat := by
  obtain ⟨side,abs,live⟩ := sign q
  simp only [trim,Bool.and_eq_true,bne_iff_ne,beq_iff_eq,
    decide_eq_true_eq,UInt64.le_iff_toNat_le,abs,live,Reduces,and_assoc]
  rw [Bool.eq_iff_iff (a:=buy) (b:=short q),side]

/-- The earlier guard permits zero quantity. Strict progress also uses
the successful allocation's positive quantity check. -/
theorem progress {pos : Int} {qty : Nat} (ok : Reduces pos buy qty) (positive : 0 < qty) :
    let next := after pos buy qty
    next.natAbs + qty = pos.natAbs ∧ next.natAbs < pos.natAbs ∧
    (next = 0 ↔ qty = pos.natAbs) ∧
    (next ≠ 0 → (next < 0 ↔ pos < 0)) := by
  obtain ⟨live,side,lim⟩ := ok
  cases buy <;> simp [after] at side ⊢ <;> omega

theorem edges :
    trim 0 false 1 = false ∧ trim 5 false 5 = true ∧ trim 5 false 6 = false ∧
    trim 5 true 1 = false ∧ trim 5 false 0 = true ∧
    trim 0x8000000000000000 true 0x8000000000000000 = true ∧
    trim 0x8000000000000000 true 0x8000000000000001 = false := by decide

end Program.DirectOrderReduction
