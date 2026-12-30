import Owner
import Venue.OwnerBook

/-! Check the actual LeanSVM subroutines used by the local program against
the host transition. Raw memory bounds remain explicit hypotheses. -/
namespace Program.OwnerProof
open LeanSVM Venue

theorem moveStep (s : SvmState) (src dst n : Ptr) :
    Owner.move src dst n s =
    match Transfer.move Custody.limit (s.readU64 src) (s.readU64 dst) n with
    | none => .err 6009 s
    | some (l,t) => .ok () ((s.writeU64 src l).writeU64 dst t) := by
  have limit : (1000000000000000 : UInt64) = Custody.limit := rfl
  simp only [Owner.move, Bind.bind, SolanaM.bind, loadU64, rawLoadU64, storeU64, rawStoreU64,
    UInt64.add_zero,SolanaM.require,Transfer.move,limit]
  by_cases h : Transfer.allowed Custody.limit (s.readU64 src) (s.readU64 dst) n = true <;>
    simp [h,SolanaM.pure,SolanaM.fail]

theorem moveReadback (s : SvmState) (src dst n : Ptr)
    (disjoint : src + 8 ≤ dst ∨ dst + 8 ≤ src)
    (ha : src ≤ 0xFFFFFFFFFFFFFFF7) (hb : dst ≤ 0xFFFFFFFFFFFFFFF7)
    {post : SvmState} (h : Owner.move src dst n s = .ok () post) :
    (post.readU64 src).toNat + n.toNat = (s.readU64 src).toNat ∧
    (post.readU64 dst).toNat = (s.readU64 dst).toNat + n.toNat ∧
    (post.readU64 src).toNat + (post.readU64 dst).toNat =
      (s.readU64 src).toNat + (s.readU64 dst).toNat := by
  rw [moveStep] at h
  split at h
  · contradiction
  · next l t hm =>
    cases h
    rw [SvmState.readU64_writeU64_disjoint _ _ _ _ disjoint.symm hb ha,
      SvmState.readU64_writeU64_same,SvmState.readU64_writeU64_same]
    have := Transfer.move_iff.mp hm
    omega

theorem bumpStep (s : SvmState) (p i : Ptr) :
    Owner.bump p i s =
    match Transfer.next (s.readU64 (p+i)) with
    | none => .err 6010 s
    | some t => .ok () (s.writeU64 (p+i) t) := by
  have last : Custody.largest.toNat = 18446744073709551615 := rfl
  have lim : (0xffffffffffffffff : UInt64) = Custody.largest := rfl
  have ok : (s.readU64 (p+i) != 0xffffffffffffffff) = true ↔
      s.readU64 (p+i) < Custody.largest := by
    rw [lim,bne_iff_ne,UInt64.lt_iff_toNat_lt,Ne,← UInt64.toNat_inj]
    have := (s.readU64 (p+i)).toNat_lt
    omega
  simp only [Owner.bump,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64,
    SolanaM.require,Transfer.next,ok]
  by_cases h : s.readU64 (p+i) < Custody.largest <;>
    simp only [h,ite_true,ite_false,SolanaM.pure,SolanaM.fail]

def emptyLeg (s : SvmState) (p : Ptr) : Bool :=
  s.readU64 (p+4) == 0 && s.readU64 (p+12) == 0 &&
  s.readU64 (p+20) == 0 && s.readU64 (p+28) == 0 && s.readU64 (p+36) == 0 &&
  s.readU64 (p+44) == 0 && s.readU64 (p+52) == 0 && s.readU64 (p+60) == 0 &&
  s.readU64 (p+68) == 0 && s.readU64 (p+84) == 0 && s.readU32 (p+92) == 0

theorem checkLeg (s : SvmState) (p : Ptr) :
    Owner.clearLeg p s = (if emptyLeg s p then .ok () s else .err 6012 s) := by
  simp only [Owner.clearLeg,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
    SolanaM.require,emptyLeg]
  split <;> rename_i h <;> simp only [h,Bool.false_eq_true,ite_true,ite_false] <;> rfl

theorem nextReadback (s : SvmState) (p i : Ptr) {post : SvmState}
    (h : Owner.bump p i s = .ok () post) :
    (post.readU64 (p+i)).toNat = (s.readU64 (p+i)).toNat + 1 := by
  rw [bumpStep] at h
  split at h
  · contradiction
  · next t ht =>
    cases h
    rw [SvmState.readU64_writeU64_same]
    exact Transfer.next_iff.mp ht

/-- Local memory representation for one schema-7 slot. -/
structure LegImage (s : SvmState) (p : Ptr) (data : Wire.Bytes) (base : Nat) : Prop where
  fits : base + 96 ≤ data.length
  wide : ∀ i : UInt64, i.toNat + 8 ≤ 96 →
    (s.readU64 (p+i)).toNat = Wire.read data (base + i.toNat) 8
  orders : (s.readU32 (p+92)).toNat = Wire.read data (base+92) 4

theorem correctLeg {s : SvmState} {p : Ptr} {data : Wire.Bytes} {base : Nat}
    (image : LegImage s p data base) :
    emptyLeg s p = true ↔ OwnerFrame.Unencumbered data base := by
  have h (i : UInt64) (hi : i.toNat + 8 ≤ 96) :
      s.readU64 (p+i) = 0 ↔ Wire.read data (base + i.toNat) 8 = 0 := by
    rw [← UInt64.toNat_inj,image.wide i hi,UInt64.toNat_zero]
  have orders : s.readU32 (p+92) = 0 ↔ Wire.read data (base+92) 4 = 0 := by
    rw [← UInt32.toNat_inj,image.orders,UInt32.toNat_zero]
  simp only [emptyLeg,Bool.and_eq_true,beq_iff_eq,orders,
    h 4 (by decide),
    h 12 (by decide),
    h 20 (by decide),
    h 28 (by decide),
    h 36 (by decide),
    h 44 (by decide),
    h 52 (by decide),
    h 60 (by decide),
    h 68 (by decide),
    h 84 (by decide),
    OwnerFrame.Unencumbered,OwnerFrame.zeroRange data _ 8 8,Nat.add_assoc,and_assoc]
  rfl

theorem clearLegOutcome {s : SvmState} {p : Ptr} {data : Wire.Bytes} {base : Nat}
    (image : LegImage s p data base) :
    (Owner.clearLeg p s = .ok () s ↔ OwnerFrame.Unencumbered data base) ∧
    (Owner.clearLeg p s = .err 6012 s ↔ ¬ OwnerFrame.Unencumbered data base) := by
  rw [checkLeg,← correctLeg image]
  cases emptyLeg s p <;> simp

def test (s : SvmState) (b : Bool) : SvmStep Unit := if b then .ok () s else .err 6012 s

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

def blockTest (s : SvmState) (p n i : Ptr) : Bool :=
  n ≤ i || (emptyLeg s p &&
    (n ≤ i+1 || (emptyLeg s (p+96) &&
      (n ≤ i+2 || (emptyLeg s (p+192) && (n ≤ i+3 || emptyLeg s (p+288)))))))

theorem scan (s : SvmState) (p n i : Ptr) :
    Owner.block p n i s = test s (blockTest s p n i) := by
  unfold Owner.block blockTest
  apply guarded
  apply both (a := emptyLeg s p) (checkLeg s p)
  apply guarded
  apply both (a := emptyLeg s (p+96)) (checkLeg s (p+96))
  apply guarded
  apply both (a := emptyLeg s (p+192)) (checkLeg s (p+192))
  apply guarded
  exact checkLeg s (p+288)

def allBlocks (s : SvmState) (m n : Ptr) : Bool :=
  blockTest s (m+154) n 0 && (blockTest s (m+538) n 4 &&
  (blockTest s (m+922) n 8 && blockTest s (m+1306) n 12))

def free (s : SvmState) (m n : Ptr) : Bool :=
  s.readU64 (m+91) == 0 && s.readU64 (m+(154+96*n)) == 0

theorem checkMargin (s : SvmState) (m : Ptr) (n : Ptr)
    (count : (s.readU32 (m+150)).toUInt64 = n) (cap : n ≤ 16) :
    Owner.clear m s = test s (free s m n && allBlocks s m n) := by
  have blocks :
      (do Owner.block (m+154) n 0
          Owner.block (m+538) n 4
          Owner.block (m+922) n 8
          Owner.block (m+1306) n 12 : SolanaM Unit) s =
        test s (allBlocks s m n) := by
    unfold allBlocks
    apply both (scan s _ _ _)
    apply both (scan s _ _ _)
    apply both (scan s _ _ _)
    exact scan s _ _ _
  unfold Owner.clear
  simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32,count,Owner.check,cap,decide_true,
    SolanaM.require,ite_true,SolanaM.pure,loadU64,rawLoadU64]
  by_cases h : free s m n = true
  · rw [h,Bool.true_and]
    unfold free at h
    simp only [h,ite_true,SolanaM.pure]
    exact blocks
  · rw [Bool.eq_false_iff.mpr h,Bool.false_and]
    unfold free at h
    simp only [h,Bool.false_eq_true,ite_false]
    rfl

def atSlot (m : Ptr) (i : Nat) := m + UInt64.ofNat (154 + 96*i)

theorem blockComplete (s : SvmState) (m n : Ptr) (i : Nat) (small : i ≤ 12) :
    blockTest s (atSlot m i) n (UInt64.ofNat i) = true ↔
      ∀ j, i ≤ j → j < i + 4 → j < n.toNat → emptyLeg s (atSlot m j) = true := by
  have step (t : Nat) : atSlot m (i+t) = atSlot m i + UInt64.ofNat (96*t) := by
    unfold atSlot
    rw [show 154 + 96*(i+t) = 154 + 96*i + 96*t by omega,UInt64.ofNat_add,UInt64.add_assoc]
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
    allBlocks s m n = true ↔ ∀ j, j < n.toNat → emptyLeg s (atSlot m j) = true := by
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

structure MarginImage (s : SvmState) (m : Ptr) (a : CashWire.Raw) : Prop where
  size : a.data.length = 1698
  capacity : Wire.read a.data 150 4 ≤ 16
  count : (s.readU32 (m+150)).toNat = Wire.read a.data 150 4
  reserved : s.readU64 (m+91) = CashWire.word a 91
  session : s.readU64 (m+(154+96*(s.readU32 (m+150)).toUInt64)) =
    CashWire.word a (154 + 96*Wire.read a.data 150 4)
  slots : ∀ i, i < Wire.read a.data 150 4 → LegImage s (atSlot m i) a.data (154 + 96*i)

theorem clearMarginOutcome {s : SvmState} {m : Ptr} {a : CashWire.Raw}
    (image : MarginImage s m a) :
    Owner.clear m s = if Venue.Owner.clear a then .ok () s else .err 6012 s := by
  let n := (s.readU32 (m+150)).toUInt64
  have count : n.toNat = Wire.read a.data 150 4 := by
    simp only [n,UInt32.toNat_toUInt64,image.count]
  have bound : n ≤ 16 := UInt64.le_iff_toNat_le.mpr (count ▸ image.capacity)
  have agree : (free s m n && allBlocks s m n) = true ↔ Venue.Owner.clear a = true := by
    rw [Bool.and_eq_true,allComplete s m n bound,count,OwnerContract.clear_iff,
      OwnerFrame.everySlot]
    simp only [free,n,image.reserved,image.session,Bool.and_eq_true,beq_iff_eq,and_assoc]
    exact and_congr_right fun _ => and_congr_right fun _ =>
      forall_congr' fun i => forall_congr' fun hi => correctLeg (image.slots i hi)
  simp only [checkMargin s m n rfl bound,test,agree]

end Program.OwnerProof
