import ObserveEmit

namespace Program.ObserveTime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents

/-! The clock is allocated once before parsing and read again after
the event on funded markets. Account data starts above this record. -/

structure Place (p : Ptr) : Prop where
  positive : p ≠ 0
  lower : p.toNat < ACC_MEM_LO.toNat
  aligned : p.toNat % 8 = 0
  fits : p.toNat+40 ≤ 2^64

structure Values (s : SvmState) (p : Ptr) (c : RiskWire.Clock) : Prop where
  slot : (s.readU64 p).toNat = c.slot
  now : (s.readU64 (p+32)).toBitVec.toInt = c.time

variable {s t : SvmState} {p : Ptr} {c : RiskWire.Clock}

theorem Values.preserved (h : Values s p c) (fit : p.toNat+40 ≤ 2^64)
    (keep : ∀ x : Ptr, p.toNat ≤ x.toNat → x.toNat < p.toNat+40 → t.mem x = s.mem x) :
    Values t p c := by
  have endPos : (p+32).toNat = p.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have same (q : Ptr) (a : p.toNat ≤ q.toNat) (b : q.toNat+8 ≤ p.toNat+40) :
      t.readU64 q = s.readU64 q := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro x lo hi
    exact keep _ (by omega) (by omega)
  constructor
  · rw [same p (by omega) (by omega),h.slot]
  · rw [same (p+32) (by omega) (by omega),h.now]

def stamp (s : SvmState) (p : Ptr) :=
  let t := s.writeU64 p s.slot
  let t := t.writeU64 (p+8) s.epochStartTimestamp
  let t := t.writeU64 (p+16) s.epoch
  let t := t.writeU64 (p+24) s.leaderScheduleEpoch
  t.writeU64 (p+32) s.unixTimestamp

structure Reading (s t : SvmState) (p : Ptr) (c : RiskWire.Clock) : Prop where
  data : Values t p c
  sp : t.stackSp = s.stackSp
  keep : ∀ x : Ptr, p.toNat+40 ≤ x.toNat → t.mem x = s.mem x
  quiet : traceOf t = traceOf s

theorem read (place : Place p) (slot : s.slot.toNat = c.slot)
    (time : s.unixTimestamp.toBitVec.toInt = c.time) :
    getClock p s = .ok 0 (stamp s p) ∧ Reading s (stamp s p) p c := by
  have nonzero : (p == 0) = false := beq_eq_false_iff_ne.mpr place.positive
  have valid : (p.toNat ≥ ACC_MEM_LO.toNat || p.toNat % 8 != 0) = false := by
    simp [Nat.not_le.mpr place.lower,place.aligned]
  have fit := place.fits
  have pos (i : Nat) (h : i ≤ 32) : (p+UInt64.ofNat i).toNat = p.toNat+i :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have p8 : (p+8).toNat = p.toNat+8 := pos 8 (by decide)
  have p16 : (p+16).toNat = p.toNat+16 := pos 16 (by decide)
  have p24 : (p+24).toNat = p.toNat+24 := pos 24 (by decide)
  have p32 : (p+32).toNat = p.toNat+32 := pos 32 (by decide)
  refine ⟨?_,⟨?_,?_⟩,rfl,?_,rfl⟩
  · simp only [getClock,sysGetClock,nonzero,valid,Bool.false_eq_true,ite_false];rfl
  · unfold stamp
    repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    rw [SvmState.readU64_writeU64_same,slot]
  · simp only [stamp,SvmState.readU64_writeU64_same,time]
  · intro x hx
    unfold stamp
    repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

theorem image {q : Ptr} {xs : Bytes} (h : Reading s t p c)
    (im : BytesAt s q xs) (above : p.toNat+40 ≤ q.toNat) : BytesAt t q xs := by
  refine ⟨im.fits,?_⟩
  intro i hi
  have fit := im.fits
  rw [h.keep _ (by rw [u64_add_ofNat_toNat_noWrap (by omega)];omega),im.data]

end Program.ObserveTime
