import ObserveProof
import StoreImage

namespace Program.ObserveRetain
open LeanSVM LeanSVM.Verify Venue Wire CashWire Owner

/-! The funding record is variable-length. A late refresh may only
advance its latest accepted timestamp and slot. -/
theorem range (f : Ptr) (n : UInt32) (fits : n.toNat ≤ 32) (room : f.toNat+283 ≤ 2^64) :
    let out := f+67+4*n.toUInt64
    (out+72).toNat = f.toNat+67+4*n.toNat+72 ∧
    (out+80).toNat = (out+72).toNat+8 ∧ (out+80).toNat+8 ≤ f.toNat+283 := by
  have cast : n.toUInt64.toNat = n.toNat := by simp
  simp only [UInt64.toNat_add,UInt64.toNat_mul,cast,show (67:UInt64).toNat = 67 by rfl,
    show (4:UInt64).toNat = 4 by rfl,show (72:UInt64).toNat = 72 by rfl,
    show (80:UInt64).toNat = 80 by rfl]
  omega

theorem late (s : SvmState) (a f clock : Ptr)
    (fits : (s.readU32 (f+63)).toNat ≤ 32) (room : f.toNat+283 ≤ 2^64)
    (sep : clock.toNat+8 ≤ f.toNat)
    (positive : 0 ≤ (s.readU64 (clock+32)).toBitVec.toInt)
    (after : (s.readU64 (a+205)).toBitVec.toInt < (s.readU64 (clock+32)).toBitVec.toInt) :
    let n := s.readU32 (f+63)
    let out := f+67+4*n.toUInt64
    let k := f.toNat+67+4*n.toNat+72
    ∃ t, Observe.retain a f clock s = .ok () t ∧
      t.readU64 (out+72) = s.readU64 (clock+32) ∧ t.readU64 (out+80) = s.readU64 clock ∧
      (∀ x : Ptr, x.toNat < k ∨ k+16 ≤ x.toNat → t.mem x = s.mem x) ∧
      OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  intro n out k
  let now := s.readU64 (clock+32)
  let deadline := s.readU64 (a+205)
  have no : (deadline < 0x8000000000000000 && now <= deadline) = false := by
    change 0 ≤ now.toBitVec.toInt at positive
    change deadline.toBitVec.toInt < now.toBitVec.toInt at after
    simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at positive after
    have lt := now.toNat_lt
    have dl := deadline.toNat_lt
    rw [← Bool.not_eq_true,Bool.and_eq_true,decide_eq_true_eq,decide_eq_true_eq,
      UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,show (0x8000000000000000:UInt64).toNat = 2^63 by rfl]
    omega
  have cap : n.toUInt64 ≤ 32 := UInt64.le_iff_toNat_le.mpr
    (show n.toUInt64.toNat ≤ 32 by simpa [n] using fits)
  obtain ⟨start,adjacent,finish⟩ := range f n fits room
  change (out+72).toNat = k at start
  change (out+80).toNat = (out+72).toNat+8 at adjacent
  change (out+80).toNat+8 ≤ f.toNat+283 at finish
  have low : f.toNat ≤ k := by unfold k; omega
  let u := s.writeU64 (out+72) now
  have keep : u.readU64 clock = s.readU64 clock :=
    MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)
  refine ⟨u.writeU64 (out+80) (s.readU64 clock),?_,?_,SvmState.readU64_writeU64_same _ _ _,?_,rfl⟩
  · unfold n at cap
    unfold now deadline at no
    simp only [Observe.retain,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU32,rawLoadU32,
      check,SolanaM.require,cap,decide_true,ite_true,SolanaM.pure,no,Bool.false_eq_true,
      ite_false,storeU64,rawStoreU64,UInt64.add_zero]
    rw [← keep]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact SvmState.readU64_writeU64_same _ _ _
  · intro x hx
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

end Program.ObserveRetain
