import LaneEndFlat

namespace Program.LaneEndEligibility
open LeanSVM Owner

open LeanSVM.Verify Venue Wire CashWire OwnerImage
open LaneEndWire LaneEndRule
open ActivateProof (pair)

variable {s : SvmState} {m l p : Ptr} {ma lane pos budget : Raw}
    {prior seq : Nat} {ledger : LaneEndCredit.Ledger}

open LaneEndGate LaneEndFlat

structure Image (s : SvmState) (m l p : Ptr) (ma lane pos : Raw) : Prop where
  margin : BytesAt s m ma.data
  marginSize : ma.data.length = 1698
  slots : Wire.read ma.data 150 4 ≤ 16
  book : BytesAt s l lane.data
  bookSize : lane.data.length = 191
  position : BytesAt s p pos.data
  positionSize : pos.data.length = 157
  live : (byte lane 190).toNat = 1 ∨ (byte lane 190).toNat = 2
  opened : byte pos 44 = 0

variable (h : Image s m l p ma lane pos)
include h

theorem condition (k : Bool) :
    guardWord s m l p k = true ↔
      withdrawable {(initial budget ma lane pos prior seq ledger) with shard := 0} k = true := by
  have no := unreserved h.margin h.book h.marginSize h.bookSize h.slots
  have active := h.live
  have closed := h.opened
  cases k
  · simp only [guardWord,Bool.false_eq_true,ite_false,Bool.and_eq_true,no,
      empty h.position h.positionSize,LaneEndFlat.cleared,withdrawable,LaneEndRule.flat,
      initial,closed,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq]
    grind
  · simp only [guardWord,ite_true,Bool.and_eq_true,no,LaneEndFlat.flat h.position h.positionSize,
      LaneEndFlat.cleared,keep h.position h.positionSize h.book h.bookSize,withdrawable,
      LaneEndRule.flat,initial,closed,Bool.or_eq_true,beq_iff_eq,
      decide_eq_true_eq]
    grind

theorem step (k : Bool) :
    LaneEnd.eligible m l p k s =
      OwnerProof.test s (withdrawable {(initial budget ma lane pos prior seq ledger) with shard := 0} k) := by
  rw [gate,Bool.eq_iff_iff.mpr (condition (budget:=budget) (prior:=prior) (seq:=seq) (ledger:=ledger) h k)]

/-- The home shard check belongs to fraction release, after the flatness test. -/
theorem admission (k : Bool) :
    (LaneEnd.eligible m l p k s = .ok () s ∧
      (s.readU64 (p+149) = 0 ∨ s.readU16 (m+80) = 0)) ↔
    withdrawable (initial budget ma lane pos prior seq ledger) k = true := by
  have f : s.readU64 (p+149) = word pos 149 :=
    OwnerRead.wordAt h.position 149 (by have := h.positionSize;omega)
  have shard : (s.readU16 (m+80)).toNat = Wire.read ma.data 80 2 :=
    OwnerRead.read16 h.margin 80 (by have := h.marginSize;omega)
  have eq : s.readU16 (m+80) = 0 ↔ Wire.read ma.data 80 2 = 0 := by
    rw [← UInt16.toNat_inj,shard,UInt16.toNat_zero]
  rw [step (budget:=budget) (prior:=prior) (seq:=seq) (ledger:=ledger) h,f,eq,LaneEndSigns.wordZero]
  have test (a : Bool) : OwnerProof.test s a = .ok () s ↔ a = true := by cases a <;> simp [OwnerProof.test]
  rw [test]
  simp only [withdrawable,LaneEndRule.flat,initial,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq]
  grind

end Program.LaneEndEligibility
