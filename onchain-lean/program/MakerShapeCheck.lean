import MakerLifetime
import MakerInit

namespace Program.MakerShapeCheck
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {xs : Bytes} {k base count i : Nat}

/-- Read the canonical region directly from its fields, including
the unused suffix, with natural-number arithmetic. -/
def slot (xs : Bytes) (base count i : Nat) :=
  let r := region xs base i
  if i < count then decide (Active xs base i) (self := by unfold Active;infer_instance)
  else r.stop == 0 && r.offset == 0 && r.slope == 0

def side (xs : Bytes) (base count : Nat) :=
  count ≤ 8 && (List.range 8).all (slot xs base count)

theorem regionCheck : slot xs base count i = true ↔
    if i < count then Active xs base i else region xs base i = ⟨0,0,0⟩ := by
  unfold slot
  split
  · simp_all
  · cases region xs base i
    simp [and_assoc]

theorem sideCheck : side xs base count = true ↔ Ladder xs base count := by
  simp only [side,Bool.and_eq_true,decide_eq_true_eq,List.all_eq_true,List.mem_range,
    regionCheck,Ladder]

def shape (xs : Bytes) (k : Nat) :=
  k+429 ≤ xs.length &&
  (Wire.read xs k 1 == 0 || Wire.read xs k 1 == 1 || Wire.read xs k 1 == 3) &&
  (1 ≤ Wire.read xs (k+1) 2 && Wire.read xs (k+1) 2 ≤ 800) &&
  (RiskWire.signed xs (k+3) 8).natAbs ≤ 100000000 &&
  (1 ≤ Wire.read xs (k+11) 8 && Wire.read xs (k+11) 8 ≤ 100000000) &&
  Wire.read xs (k+19) 8 ≤ 1000 && Wire.read xs (k+27) 8 ≤ 100000000 &&
  Wire.read xs (k+35) 8 ≤ 100000000 &&
  (0 < Wire.read xs (k+43) 1 || 0 < Wire.read xs (k+44) 1) &&
  side xs (k+45) (Wire.read xs (k+43) 1) && side xs (k+237) (Wire.read xs (k+44) 1)

theorem valid : shape xs k = true ↔ Valid xs k := by
  simp only [shape,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq,
    Valid,sideCheck,and_assoc,or_assoc]

end Program.MakerShapeCheck
