import LaneEndSigns

namespace Program.LaneEndGate
open LeanSVM Owner

open LeanSVM.Verify Venue Wire CashWire OwnerImage
open LaneEndWire LaneEndRule
open ActivateProof (pair)

variable {s : SvmState} {m l p : Ptr} {ma lane pos budget : Raw}
    {prior seq : Nat} {ledger : LaneEndCredit.Ledger}

open LaneEndSigns

def free (s : SvmState) (m l : Ptr) : Bool :=
  s.readU64 (l+150) == 0 && s.readU64 (m+(154+96*(s.readU32 (m+150)).toUInt64)) == 0

def flatNoOrders (s : SvmState) (p : Ptr) : Bool :=
  s.readU64 (p+57) == 0 && s.readU64 (p+65) == 0 && s.readU64 (p+73) == 0 &&
    s.readU64 (p+81) == 0 && s.readU64 (p+89) == 0 && s.readU64 (p+137) == 0 &&
    s.readU32 (p+145) == 0

def canKeep (s : SvmState) (l p : Ptr) : Bool :=
  allowed (s.readU64 (p+97)) (s.readU64 (p+105)) (s.readU64 (p+113)) (s.readU64 (p+121)) &&
    (s.readU8 (l+190) == 1 || s.readU64 (p+45) != 0 || s.readU64 (p+149) != 0)

def guardWord (s : SvmState) (m l p : Ptr) (keep : Bool) : Bool :=
  free s m l && if keep then flatNoOrders s p && canKeep s l p else OwnerProof.emptyLeg s (p+53)

theorem gate (s : SvmState) (m l p : Ptr) (keep : Bool) :
    LaneEnd.eligible m l p keep s = OwnerProof.test s (guardWord s m l p keep) := by
  cases h : free s m l <;> simp only [guardWord,h] <;> unfold free at h
  · simp only [LaneEnd.eligible,OwnerProof.test,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,
      loadU64,rawLoadU64,SolanaM.require,h,Bool.false_eq_true,ite_false,Bool.false_and];rfl
  cases keep
  · simp only [LaneEnd.eligible,OwnerProof.test,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,
      loadU64,rawLoadU64,SolanaM.require,h,Bool.false_eq_true,ite_false,ite_true,
      Bool.true_and,SolanaM.pure,OwnerProof.checkLeg]
  cases a : flatNoOrders s p <;> cases b : canKeep s l p <;>
    simp only [flatNoOrders,canKeep,allowed] at a b <;>
    simp only [LaneEnd.eligible,OwnerProof.test,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,
      loadU64,rawLoadU64,loadU8,rawLoadU8,SolanaM.require,a,b,h,ite_true,Bool.false_eq_true,
      ite_false,Bool.true_and,Bool.false_and,SolanaM.pure,SolanaM.fail] <;> rfl

theorem unreserved (a : BytesAt s m ma.data) (b : BytesAt s l lane.data)
    (ms : ma.data.length = 1698) (ls : lane.data.length = 191)
    (cap : Wire.read ma.data 150 4 ≤ 16) :
    free s m l = true ↔
      Wire.read lane.data 150 8 = 0 ∧ Wire.read ma.data (154+96*Wire.read ma.data 150 4) 8 = 0 := by
  have slot := (OwnerRead.margin a ms cap).session
  have base : s.readU64 (l+150) = word lane 150 := OwnerRead.wordAt b 150 (by omega)
  simp only [free,slot,base,Bool.and_eq_true,beq_iff_eq,wordZero]

end Program.LaneEndGate
