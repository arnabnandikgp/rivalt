import LaneEndGate

namespace Program.LaneEndFlat
open LeanSVM Owner

open LeanSVM.Verify Venue Wire CashWire OwnerImage
open LaneEndWire LaneEndRule
open ActivateProof (pair)

variable {s : SvmState} {m l p : Ptr} {ma lane pos budget : Raw}
    {prior seq : Nat} {ledger : LaneEndCredit.Ledger}

open LaneEndGate LaneEndSigns

def cleared (pos : Raw) : Prop :=
  RiskWire.signed pos.data 57 8 = 0 ∧ RiskWire.signed pos.data 65 16 = 0 ∧
    RiskWire.signed pos.data 81 16 = 0 ∧ Wire.read pos.data 137 8 = 0 ∧
    Wire.read pos.data 145 4 = 0

theorem flat (h : BytesAt s p pos.data) (len : pos.data.length = 157) :
    flatNoOrders s p = true ↔ cleared pos := by
  have a : (s.readU64 (p+57)).toBitVec.toInt = RiskWire.signed pos.data 57 8 :=
    OwnerDelegate.signedRead (read64 h 57 (by omega))
  have b : RiskWire.signed pos.data 65 16 = pair (s.readU64 (p+65)) (s.readU64 (p+73)) :=
    ActivateBounds.signed h 65 (by omega)
  have c : RiskWire.signed pos.data 81 16 = pair (s.readU64 (p+81)) (s.readU64 (p+89)) :=
    ActivateBounds.signed h 81 (by omega)
  have d : (s.readU64 (p+137)).toNat = Wire.read pos.data 137 8 := read64 h 137 (by omega)
  have e : (s.readU32 (p+145)).toNat = Wire.read pos.data 145 4 := read32 h 145 (by omega)
  have z (x : UInt64) : x.toNat = 0 ↔ x = 0 := by rw [← UInt64.toNat_inj,UInt64.toNat_zero]
  have v (x : UInt32) : x.toNat = 0 ↔ x = 0 := by rw [← UInt32.toNat_inj,UInt32.toNat_zero]
  simp only [flatNoOrders,cleared,← a,b,c,← d,← e,singleZero,pairZero,z,v,
    Bool.and_eq_true,beq_iff_eq,and_assoc]

theorem empty (h : BytesAt s p pos.data) (len : pos.data.length = 157) :
    OwnerProof.emptyLeg s (p+53) = true ↔ cleared pos ∧
      RiskWire.signed pos.data 97 16 = 0 ∧ RiskWire.signed pos.data 113 16 = 0 := by
  have t : RiskWire.signed pos.data 97 16 = pair (s.readU64 (p+97)) (s.readU64 (p+105)) :=
    ActivateBounds.signed h 97 (by omega)
  have f : RiskWire.signed pos.data 113 16 = pair (s.readU64 (p+113)) (s.readU64 (p+121)) :=
    ActivateBounds.signed h 113 (by omega)
  rw [← flat h len,t,f,pairZero,pairZero]
  simp only [OwnerProof.emptyLeg,flatNoOrders,Bool.and_eq_true,beq_iff_eq,UInt64.add_assoc]
  grind

theorem keep (h : BytesAt s p pos.data) (len : pos.data.length = 157)
    (hl : BytesAt s l lane.data) (ll : lane.data.length = 191) :
    canKeep s l p = true ↔
      (0 ≤ RiskWire.signed pos.data 97 16 ∧ 0 ≤ RiskWire.signed pos.data 113 16 ∧
        (0 < RiskWire.signed pos.data 97 16 ∨ 0 < RiskWire.signed pos.data 113 16)) ∧
      ((byte lane 190).toNat = 1 ∨ 0 < Wire.read pos.data 45 8 ∨ 0 < Wire.read pos.data 149 8) := by
  have t : RiskWire.signed pos.data 97 16 = pair (s.readU64 (p+97)) (s.readU64 (p+105)) :=
    ActivateBounds.signed h 97 (by omega)
  have f : RiskWire.signed pos.data 113 16 = pair (s.readU64 (p+113)) (s.readU64 (p+121)) :=
    ActivateBounds.signed h 113 (by omega)
  have a : s.readU8 (l+190) = byte lane 190 := AccountImage.asByte hl 190 (by omega)
  have b : s.readU64 (p+45) = word pos 45 := OwnerRead.wordAt h 45 (by omega)
  have c : s.readU64 (p+149) = word pos 149 := OwnerRead.wordAt h 149 (by omega)
  simp only [canKeep,Bool.and_eq_true,positive,t,f,Bool.or_eq_true,a,b,c,beq_iff_eq,
    bne_iff_ne,Ne,wordZero,← UInt8.toNat_inj,show (1 : UInt8).toNat = 1 by rfl]
  omega

end Program.LaneEndFlat
