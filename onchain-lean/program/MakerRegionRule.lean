import MakerRegionStep

namespace Program.MakerRegionRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x : Bytes} {k i base count : Nat} {s t : SvmState}
    {p first stop amount slope previous index size lastPrice : Ptr}

open MakerRegionPrice MakerRegionStep

def carry (x : Bytes) (base i : Nat) : Nat :=
  if i = 0 then 0 else last x base (i-1)

def ValidAt (x : Bytes) (base count i : Nat) :=
  if i < count then Active x base i else region x base i = ⟨0,0,0⟩

structure Input (x : Bytes) (base count i : Nat) (first stop amount slope previous index size : Ptr) : Prop where
  pos : index.toNat = i
  width : size.toNat = count
  start : first.toNat = MakerShape.start x base i
  endAt : stop.toNat = (region x base i).stop
  offset : amount.toNat = (region x base i).offset
  rate : slope.toNat = (region x base i).slope
  prior : i < count → previous.toNat = carry x base i

variable (h : Input x base count i first stop amount slope previous index size)
include h

theorem active (used : i < count) :
    Active x base i ↔ tests first stop amount slope previous = true ∧
      price first stop amount slope ≤ 1000000 := by
  have prev : carry x base i ≤ (region x base i).offset ↔
      i = 0 ∨ last x base (i-1) ≤ (region x base i).offset := by
    unfold carry
    split <;> omega
  rw [permitted,h.prior used,h.start,h.endAt,h.offset,h.rate,prev]
  rfl

theorem inactive :
    (stop == 0 && amount == 0 && slope == 0) = true ↔ region x base i = ⟨0,0,0⟩ := by
  simp only [Bool.and_eq_true,beq_iff_eq,← UInt64.toNat_inj,h.endAt,h.offset,h.rate]
  cases region x base i
  simp [and_assoc]

theorem accepted :
    (∃ n, compute first stop amount slope previous index size = some n) ↔ ValidAt x base count i := by
  have le : index ≥ size ↔ count ≤ i := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,h.pos,h.width]
  by_cases used : i < count
  · simp only [compute,ValidAt,le,Nat.not_le.mpr used,ite_false,used,ite_true,active h used,
      decide_eq_true_eq]
    split <;> simp_all
  · simp only [compute,ValidAt,le,Nat.le_of_not_gt used,ite_true,used,ite_false,← inactive h]
    split <;> simp_all

theorem carried (used : i < count)
    (ok : compute first stop amount slope previous index size = some lastPrice) :
    lastPrice.toNat = carry x base (i+1) := by
  have lt : ¬index ≥ size := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,h.pos,h.width]
    omega
  have valid := (accepted h).mp ⟨_,ok⟩
  rw [ValidAt,ite_eq_left used,active h used] at valid
  simp only [compute,lt,ite_false,valid.1,ite_true,decide_eq_true valid.2,Option.some.injEq] at ok
  rw [← ok,MakerRegionPrice.exact valid.1,h.start,h.endAt,h.offset,h.rate]
  simp [carry,last]

end Program.MakerRegionRule
