import ObserveProof
import OwnerRead

namespace Program.ObserveMakers
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage

/-! Each group of four compares its last maker with the next group's
first maker, unless it has already reached the end of the signed list. -/

def test (s : SvmState) (b : Bool) : SvmStep Unit := if b then .ok () s else .err 6029 s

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

def less (s : SvmState) (p q : Ptr) := decide (s.readU32 p < s.readU32 q)

theorem next (s : SvmState) (p i j : Ptr) {k : Unit → SolanaM Unit} {b : Bool}
    (hb : k () s = test s b) :
    (loadU32 p i >>= fun x => loadU32 p j >>= fun y => SolanaM.require (x < y) 6029 >>= k) s =
      test s (less s (p+i) (p+j) && b) := by
  cases h : decide (s.readU32 (p+i) < s.readU32 (p+j)) <;>
    simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32,SolanaM.require,h,less,
      Bool.false_eq_true,ite_false,ite_true,SolanaM.pure,SolanaM.fail,Bool.true_and,Bool.false_and]
  · rfl
  · exact hb

def block (s : SvmState) (p n i : Ptr) :=
  n ≤ i+1 || (less s p (p+4) &&
    (n ≤ i+2 || (less s (p+4) (p+8) &&
      (n ≤ i+3 || (less s (p+8) (p+12) && (n ≤ i+4 || less s (p+12) (p+16)))))))

theorem scan (s : SvmState) (p n i : Ptr) :
    Observe.ascending p n i s = test s (block s p n i) := by
  unfold Observe.ascending block
  apply guarded
  have start := @next s p 0 4
  simp only [UInt64.add_zero] at start
  apply start
  apply guarded
  apply next
  apply guarded
  apply next
  apply guarded
  cases h : decide (s.readU32 (p+12) < s.readU32 (p+16)) <;>
    simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32,SolanaM.require,h,less,test,
      Bool.false_eq_true,ite_false,ite_true,SolanaM.pure,SolanaM.fail]

def atSlot (m : Ptr) (i : Nat) := m + UInt64.ofNat (33 + 4*i)

theorem blockComplete (s : SvmState) (m n : Ptr) (i : Nat) (small : i ≤ 28) :
    block s (atSlot m i) n (UInt64.ofNat i) = true ↔
      ∀ j, i ≤ j → j < i + 4 → j+1 < n.toNat → less s (atSlot m j) (atSlot m (j+1)) = true := by
  have step (t : Nat) : atSlot m (i+t) = atSlot m i + UInt64.ofNat (4*t) := by
    unfold atSlot
    rw [show 33 + 4*(i+t) = 33 + 4*i + 4*t by omega,UInt64.ofNat_add,UInt64.add_assoc]
  have readAt (k : Nat) (hk : k ≤ 4) : (UInt64.ofNat i + UInt64.ofNat k).toNat = i+k := by
    rw [← UInt64.ofNat_add,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have h1 : (UInt64.ofNat i + 1).toNat = i+1 := readAt 1 (by decide)
  have h2 : (UInt64.ofNat i + 2).toNat = i+2 := readAt 2 (by decide)
  have h3 : (UInt64.ofNat i + 3).toNat = i+3 := readAt 3 (by decide)
  have h4 : (UInt64.ofNat i + 4).toNat = i+4 := readAt 4 (by decide)
  have e1 : atSlot m i + 4 = atSlot m (i+1) := (step 1).symm
  have e2 : atSlot m i + 8 = atSlot m (i+2) := (step 2).symm
  have e3 : atSlot m i + 12 = atSlot m (i+3) := (step 3).symm
  have e4 : atSlot m i + 16 = atSlot m (i+4) := (step 4).symm
  simp only [block,Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    h1,h2,h3,h4,e1,e2,e3,e4]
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


theorem ordered (v : Nat → Nat) (n : Nat) :
    ((List.range n).map v).Pairwise (· < ·) ↔ ∀ j, j+1 < n → v j < v (j+1) := by
  rw [List.pairwise_iff_getElem]
  simp only [List.length_map,List.length_range,List.getElem_map,List.getElem_range]
  constructor
  · intro h j hj
    exact h j (j+1) (by omega) hj (by omega)
  · intro h i j hi hj lt
    induction j with
    | zero => omega
    | succ j ih =>
      by_cases eq : i = j
      · subst i
        exact h j hj
      exact Nat.lt_trans (ih (by omega) (by omega)) (h j hj)

def blocks (s : SvmState) (m n : Ptr) :=
  block s (m+33) n 0 &&
  (block s (m+49) n 4 &&
  (block s (m+65) n 8 &&
  (block s (m+81) n 12 &&
  (block s (m+97) n 16 &&
  (block s (m+113) n 20 &&
  (block s (m+129) n 24 &&
  (block s (m+145) n 28)))))))

theorem all (s : SvmState) (m n : Ptr) (cap : n ≤ 32) :
    blocks s m n = true ↔
      ∀ j, j+1 < n.toNat → less s (atSlot m j) (atSlot m (j+1)) = true := by
  change (block s (atSlot m 0) n (UInt64.ofNat 0) &&
    (block s (atSlot m 4) n (UInt64.ofNat 4) &&
    (block s (atSlot m 8) n (UInt64.ofNat 8) &&
    (block s (atSlot m 12) n (UInt64.ofNat 12) &&
    (block s (atSlot m 16) n (UInt64.ofNat 16) &&
    (block s (atSlot m 20) n (UInt64.ofNat 20) &&
    (block s (atSlot m 24) n (UInt64.ofNat 24) &&
    (block s (atSlot m 28) n (UInt64.ofNat 28))))))))) = true ↔ _
  simp only [Bool.and_eq_true,blockComplete s m n 0 (by decide),
    blockComplete s m n 4 (by decide),
    blockComplete s m n 8 (by decide),
    blockComplete s m n 12 (by decide),
    blockComplete s m n 16 (by decide),
    blockComplete s m n 20 (by decide),
    blockComplete s m n 24 (by decide),
    blockComplete s m n 28 (by decide)]
  have bound : n.toNat ≤ 32 := UInt64.le_iff_toNat_le.mp cap
  constructor
  · rintro ⟨a,b,c,d,e,f,g,h⟩ j hj
    have cases : (0 ≤ j ∧ j < 4) ∨
        (4 ≤ j ∧ j < 8) ∨
        (8 ≤ j ∧ j < 12) ∨
        (12 ≤ j ∧ j < 16) ∨
        (16 ≤ j ∧ j < 20) ∨
        (20 ≤ j ∧ j < 24) ∨
        (24 ≤ j ∧ j < 28) ∨
        (28 ≤ j ∧ j < 32) := by omega
    rcases cases with k|k|k|k|k|k|k|k
    · exact a j k.1 k.2 hj
    · exact b j k.1 k.2 hj
    · exact c j k.1 k.2 hj
    · exact d j k.1 k.2 hj
    · exact e j k.1 k.2 hj
    · exact f j k.1 k.2 hj
    · exact g j k.1 k.2 hj
    · exact h j k.1 k.2 hj
  · intro h
    exact ⟨fun j _ _ => h j,
      fun j _ _ => h j,
      fun j _ _ => h j,
      fun j _ _ => h j,
      fun j _ _ => h j,
      fun j _ _ => h j,
      fun j _ _ => h j,
      fun j _ _ => h j⟩

def sorted (ix : Bytes) (n : Nat) :=
  ((List.range n).map (fun i => Wire.read ix (33+4*i) 4)).Pairwise (· < ·)

theorem complete {s : SvmState} {p : Ptr} {ix : Bytes} (im : BytesAt s p ix)
    (n : UInt64) (cap : n ≤ 32) (len : ix.length = 33+4*n.toNat) :
    blocks s p n = true ↔ sorted ix n.toNat := by
  have read (i : Nat) (hi : i < n.toNat) :
      (s.readU32 (atSlot p i)).toNat = Wire.read ix (33+4*i) 4 := read32 im _ (by omega)
  rw [all s p n cap,sorted,ordered]
  apply forall_congr'
  intro j
  apply imp_congr_right
  intro lt
  rw [less,decide_eq_true_eq,UInt32.lt_iff_toNat_lt,read j (by omega),read (j+1) lt]

def terms (s : SvmState) (ix n : Ptr) :=
  let impact := s.readU64 (ix+9)
  impact > 0 && impact <= 1000000000000000 &&
    s.readU16 (ix+17) <= 10000 && s.readU16 (ix+19) <= 10000 &&
    s.readU64 (ix+21) > 0 && 0 < n && n <= 32

theorem params (s : SvmState) (p n : Ptr) :
    Observe.params p n s = test s (terms s p n && blocks s p n) := by
  unfold Observe.params blocks
  simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU16,rawLoadU16]
  apply both (show SolanaM.require (terms s p n) 6029 s = test s (terms s p n) by
    cases h : terms s p n <;> rfl)
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  apply both (scan s _ _ _)
  exact scan s _ _ _

def valid (ix : Bytes) (n : Nat) :=
  0 < Wire.read ix 9 8 ∧ Wire.read ix 9 8 ≤ 10^15 ∧
  Wire.read ix 17 2 ≤ 10000 ∧ Wire.read ix 19 2 ≤ 10000 ∧
  0 < Wire.read ix 21 8 ∧ 0 < n ∧ n ≤ 32 ∧ sorted ix n

theorem params_iff {s : SvmState} {p : Ptr} {ix : Bytes} (im : BytesAt s p ix)
    (n : UInt64) (len : ix.length = 33+4*n.toNat) (t : SvmState) :
    Observe.params p n s = .ok () t ↔ valid ix n.toNat ∧ t = s := by
  have ok : terms s p n = true ↔ 0 < Wire.read ix 9 8 ∧ Wire.read ix 9 8 ≤ 10^15 ∧
      Wire.read ix 17 2 ≤ 10000 ∧ Wire.read ix 19 2 ≤ 10000 ∧
      0 < Wire.read ix 21 8 ∧ 0 < n.toNat ∧ n.toNat ≤ 32 := by
    simp only [terms,Bool.and_eq_true,decide_eq_true_eq,gt_iff_lt,
      UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,UInt16.le_iff_toNat_le,
      show (s.readU64 (p+9)).toNat = _ from read64 im 9 (by omega),
      show (s.readU64 (p+21)).toNat = _ from read64 im 21 (by omega),
      show (s.readU16 (p+17)).toNat = _ from OwnerRead.read16 im 17 (by omega),
      show (s.readU16 (p+19)).toNat = _ from OwnerRead.read16 im 19 (by omega),and_assoc]
    rfl
  have result (b : Bool) : test s b = .ok () t ↔ b = true ∧ t = s := by
    cases b <;> simp [test,eq_comm]
  rw [params,result,Bool.and_eq_true,ok]
  by_cases cap : n ≤ 32
  · rw [complete im n cap len]
    simp only [valid,and_assoc]
  · have big : ¬ n.toNat ≤ 32 := fun h => cap (UInt64.le_iff_toNat_le.mpr h)
    simp [valid,big]

end Program.ObserveMakers
