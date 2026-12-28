import Register
import StoreImage
import Venue.Registry

namespace Program.RegisterFlat
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage

/-! Cross registration only requires flat quantities. Read exactly the
active prefix of the sixteen slots, including the last one. -/
def test (s : SvmState) (b : Bool) : SvmStep Unit := if b then .ok () s else .err 6023 s

theorem both {s : SvmState} {f : SolanaM Unit} {k : Unit → SolanaM Unit} {a b : Bool}
    (ha : f s = test s a) (hb : k () s = test s b) :
    (f >>= k) s = test s (a && b) := by
  simp only [Bind.bind,SolanaM.bind,ha]
  cases a <;> simp [test] at hb ⊢
  exact hb

theorem guarded {s : SvmState} (p : Prop) [Decidable p] {f : SolanaM Unit} {b : Bool}
    (hb : f s = test s b) :
    (if p then (pure () : SolanaM Unit) else f) s = test s (decide p || b) := by
  by_cases h : p
  · simp [h]; rfl
  · simp [h,hb]

def zeroLots (s : SvmState) (p : Ptr) := s.readU64 p == 0

theorem next (s : SvmState) (p off : Ptr) {k : Unit → SolanaM Unit} {b : Bool}
    (hb : k () s = test s b) :
    (loadU64 p off >>= fun x => SolanaM.require (x == 0) 6023 >>= k) s =
      test s (zeroLots s (p+off) && b) := by
  cases h : s.readU64 (p+off) == 0 <;>
    simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,h,zeroLots,
      Bool.false_eq_true,ite_false,ite_true,SolanaM.pure,SolanaM.fail,Bool.true_and,Bool.false_and]
  · rfl
  · exact hb

def blockTest (s : SvmState) (p n i : Ptr) : Bool :=
  n ≤ i || (zeroLots s p &&
    (n ≤ i+1 || (zeroLots s (p+96) &&
      (n ≤ i+2 || (zeroLots s (p+192) && (n ≤ i+3 || zeroLots s (p+288)))))))

theorem scan (s : SvmState) (p n i : Ptr) :
    Register.flatBlock p n i s = test s (blockTest s p n i) := by
  unfold Register.flatBlock blockTest
  apply guarded
  have start := @next s p 0
  simp only [UInt64.add_zero] at start
  apply start
  apply guarded
  apply next
  apply guarded
  apply next
  apply guarded
  cases h : s.readU64 (p+288) == 0 <;>
    simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,h,zeroLots,test,
      Bool.false_eq_true,ite_false,ite_true,SolanaM.pure,SolanaM.fail]

def allBlocks (s : SvmState) (m n : Ptr) : Bool :=
  blockTest s (m+158) n 0 && (blockTest s (m+542) n 4 &&
  (blockTest s (m+926) n 8 && blockTest s (m+1310) n 12))

def atSlot (m : Ptr) (i : Nat) := m + UInt64.ofNat (158 + 96*i)

theorem blockComplete (s : SvmState) (m n : Ptr) (i : Nat) (small : i ≤ 12) :
    blockTest s (atSlot m i) n (UInt64.ofNat i) = true ↔
      ∀ j, i ≤ j → j < i + 4 → j < n.toNat → zeroLots s (atSlot m j) = true := by
  have step (t : Nat) : atSlot m (i+t) = atSlot m i + UInt64.ofNat (96*t) := by
    unfold atSlot
    rw [show 158 + 96*(i+t) = 158 + 96*i + 96*t by omega,UInt64.ofNat_add,UInt64.add_assoc]
  have readAt (k : Nat) (hk : k ≤ 3) : (UInt64.ofNat i + UInt64.ofNat k).toNat = i+k := by
    rw [← UInt64.ofNat_add,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have hi : (UInt64.ofNat i).toNat = i := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have h1 : (UInt64.ofNat i + 1).toNat = i+1 := readAt 1 (by decide)
  have h2 : (UInt64.ofNat i + 2).toNat = i+2 := readAt 2 (by decide)
  have h3 : (UInt64.ofNat i + 3).toNat = i+3 := readAt 3 (by decide)
  have e1 : atSlot m i + 96 = atSlot m (i+1) := (step 1).symm
  have e2 : atSlot m i + 192 = atSlot m (i+2) := (step 2).symm
  have e3 : atSlot m i + 288 = atSlot m (i+3) := (step 3).symm
  simp only [blockTest,Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    hi,h1,h2,h3,e1,e2,e3]
  constructor
  · intro h j low high lt
    have cases : j = i ∨ j = i+1 ∨ j = i+2 ∨ j = i+3 := by omega
    rcases cases with rfl|rfl|rfl|rfl <;> grind
  · intro h
    have a := h i (by omega) (by omega)
    have b := h (i+1) (by omega) (by omega)
    have c := h (i+2) (by omega) (by omega)
    have d := h (i+3) (by omega) (by omega)
    grind

theorem allComplete (s : SvmState) (m n : Ptr) (cap : n ≤ 16) :
    allBlocks s m n = true ↔ ∀ j, j < n.toNat → zeroLots s (atSlot m j) = true := by
  change (blockTest s (atSlot m 0) n (UInt64.ofNat 0) &&
    (blockTest s (atSlot m 4) n (UInt64.ofNat 4) &&
    (blockTest s (atSlot m 8) n (UInt64.ofNat 8) &&
    blockTest s (atSlot m 12) n (UInt64.ofNat 12)))) = true ↔ _
  simp only [Bool.and_eq_true,blockComplete s m n 0 (by decide),blockComplete s m n 4 (by decide),
    blockComplete s m n 8 (by decide),blockComplete s m n 12 (by decide)]
  have bound : n.toNat ≤ 16 := UInt64.le_iff_toNat_le.mp cap
  constructor
  · rintro ⟨a,b,c,d⟩ j hj
    have cases : j < 4 ∨ (4 ≤ j ∧ j < 8) ∨ (8 ≤ j ∧ j < 12) ∨ (12 ≤ j ∧ j < 16) := by omega
    rcases cases with h|h|h|h
    · exact a j (by omega) h hj
    · exact b j h.1 h.2 hj
    · exact c j h.1 h.2 hj
    · exact d j h.1 h.2 hj
  · intro h
    exact ⟨fun j _ _ => h j,fun j _ _ => h j,fun j _ _ => h j,fun j _ _ => h j⟩

theorem scanAll (s : SvmState) (m : Ptr) :
    Register.flat m s = test s (allBlocks s m (s.readU32 (m+150)).toUInt64) := by
  unfold Register.flat allBlocks
  simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32]
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  exact scan s _ _ _

theorem flat {s : SvmState} {m : Ptr} {a : Raw} (im : BytesAt s m a.data)
    (size : a.data.length = 1698) (cap : Wire.read a.data 150 4 ≤ 16) :
    Register.flat m s = if Registry.flat a then .ok () s else .err 6023 s := by
  let n := (s.readU32 (m+150)).toUInt64
  have count : n.toNat = Wire.read a.data 150 4 := by
    rw [show n.toNat = (s.readU32 (m+150)).toNat by simp [n]]
    exact read32 im 150 (by omega)
  have small : n ≤ 16 := UInt64.le_iff_toNat_le.mpr (count ▸ cap : n.toNat ≤ 16)
  have same : allBlocks s m n = Registry.flat a := by
    rw [Bool.eq_iff_iff,allComplete s m n small,Registry.flat_iff,count]
    apply forall_congr'
    intro j
    apply forall_congr'
    intro hj
    simp only [zeroLots,beq_iff_eq,atSlot,← UInt64.toNat_inj,UInt64.toNat_zero]
    rw [read64 im _ (by omega)]
  rw [scanAll]
  change test s (allBlocks s m n) = _
  rw [same]
  rfl

end Program.RegisterFlat
