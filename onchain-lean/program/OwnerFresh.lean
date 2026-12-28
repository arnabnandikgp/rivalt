import OwnerScan

/-! Read back the new slot, including the initial generation, directly
from the stores at the end of the membership routine. -/
namespace Program.OwnerFresh
open LeanSVM LeanSVM.Verify Venue OwnerScan

def fieldPtr (x : Ptr) (i : Nat) : Ptr := x + UInt64.ofNat (4+8*i)
def value (i : Nat) : UInt64 := if i = 9 then 1 else 0
def fields (s : SvmState) (x : Ptr) : Nat → SvmState
  | 0 => s
  | n+1 => (fields s x n).writeU64 (fieldPtr x n) (value n)

def fresh (s : SvmState) (x : Ptr) (id : UInt32) :=
  (fields (s.writeU32 x id) x 11).writeU32 (x+92) 0

theorem fieldOffset (x : Ptr) (fits : x.toNat + 96 ≤ 2^64) (i : Nat) (hi : i < 11) :
    (fieldPtr x i).toNat = x.toNat + (4+8*i) :=
  u64_add_ofNat_toNat_noWrap (by omega)

theorem fieldsKeep (s : SvmState) (x : Ptr) (fits : x.toNat + 96 ≤ 2^64) (n : Nat) (hn : n ≤ 11)
    (p : Ptr) (out : p.toNat < x.toNat + 4 ∨ x.toNat + 4 + 8*n ≤ p.toNat) :
    (fields s x n).mem p = s.mem p := by
  induction n with
  | zero => rfl
  | succ n ih =>
    have eq := fieldOffset x fits n hn
    rw [fields,MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    exact ih (by omega) (by omega)

theorem fieldsRead (s : SvmState) (x : Ptr) (fits : x.toNat + 96 ≤ 2^64) (n : Nat) (hn : n ≤ 11)
    (i : Nat) (hi : i < n) :
    (fields s x n).readU64 (fieldPtr x i) = value i := by
  induction n with
  | zero => omega
  | succ n ih =>
    rw [fields]
    by_cases eq : i = n
    · subst i; exact SvmState.readU64_writeU64_same _ _ _
    have right := fieldOffset x fits n hn
    have left := fieldOffset x fits i (by omega)
    rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact ih (by omega) (by omega)

structure Empty (s : SvmState) (x : Ptr) (id : UInt32) : Prop where
  market : s.readU32 x = id
  words : ∀ i, i < 11 → s.readU64 (fieldPtr x i) = value i
  orders : s.readU32 (x+92) = 0

theorem newSlot (s : SvmState) (x : Ptr) (id : UInt32) (fits : x.toNat + 96 ≤ 2^64) :
    Empty (fresh s x id) x id ∧ (∀ p, ¬ inSpanNat x 96 p → (fresh s x id).mem p = s.mem p) := by
  have endPtr : (x+92).toNat = x.toNat + 92 :=
    u64_add_ofNat_toNat_noWrap (a := x) (k := 92) (by omega)
  unfold fresh
  refine ⟨⟨?_,?_,?_⟩,?_⟩
  · rw [MemBytes.readU32_writeU32_disj _ _ _ _ (by omega) (by omega) (by omega)]
    refine Eq.trans (MemBytes.readU32_of_mem_eq (s2 := s.writeU32 x id) (by omega) ?_)
      (MemBytes.readU32_writeU32_self _ _ _)
    exact fun p _ hi => fieldsKeep _ _ fits _ (by decide) _ (Or.inl hi)
  · intro i hi
    have offset := fieldOffset x fits i hi
    rw [MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact fieldsRead _ _ fits 11 (by decide) i hi
  · exact MemBytes.readU32_writeU32_self _ _ _
  · intro p outside
    unfold inSpanNat at outside
    rw [MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega),
      fieldsKeep _ _ fits 11 (by decide) _ (by omega),
      MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)]

def metadata (s : SvmState) (m base n : Ptr) :=
  (s.writeU64 (base+96*(n+1)) 0).writeU32 (m+150) (n+1).toUInt32

theorem finishStep (s : SvmState) (m base n target pos : Ptr) :
    finish m base n target pos s = Owner.bump m 101
      (metadata (fresh s (base + 96*pos) target.toUInt32) m base n) := by
  simp only [finish,Bind.bind,SolanaM.bind,storeU32,rawStoreU32,storeU64,rawStoreU64,
    UInt64.add_zero,metadata,fresh,fields]
  rfl

abbrev endPtr (base n : Ptr) := base+96*(n+1)

structure Layout (m base n : Ptr) : Prop where
  head : (m+101).toNat + 8 ≤ (m+150).toNat
  slots : (m+150).toNat + 4 = base.toNat
  tail : (endPtr base n).toNat = base.toNat + 96*(n.toNat+1)
  room : (endPtr base n).toNat + 8 ≤ 2^64

theorem layout (m n : Ptr) (fits : m.toNat + 1698 ≤ 2^64) (bound : n.toNat ≤ 15) :
    Layout m (m+154) n := by
  have endAt : (endPtr (m+154) n).toNat = m.toNat + 154 + 96*(n.toNat+1) := by
    simp only [endPtr,UInt64.toNat_add,UInt64.toNat_mul,show (96:UInt64).toNat = 96 by rfl,
      show (154:UInt64).toNat = 154 by rfl,UInt64.toNat_one]
    omega
  constructor
  · simp only [UInt64.toNat_add,show (101:UInt64).toNat = 101 by rfl,
      show (150:UInt64).toNat = 150 by rfl]; omega
  · simp only [UInt64.toNat_add,show (150:UInt64).toNat = 150 by rfl,
      show (154:UInt64).toNat = 154 by rfl]; omega
  · rw [endAt,UInt64.toNat_add,show (154:UInt64).toNat = 154 by rfl]; omega
  · omega

def complete (s : SvmState) (m base n rev : Ptr) :=
  (metadata s m base n).writeU64 (m+101) rev

theorem header (s : SvmState) (m base n rev : Ptr) (h : Layout m base n) :
    (complete s m base n rev).readU64 (m+101) = rev ∧
    (complete s m base n rev).readU32 (m+150) = (n+1).toUInt32 ∧
    (complete s m base n rev).readU64 (endPtr base n) = 0 ∧
    ∀ p, ¬ inSpanNat (m+101) 8 p → ¬ inSpanNat (m+150) 4 p →
      ¬ inSpanNat (endPtr base n) 8 p → (complete s m base n rev).mem p = s.mem p := by
  obtain ⟨head,slots,tail,space⟩ := h
  unfold complete metadata
  refine ⟨SvmState.readU64_writeU64_same _ _ _,?_,?_,?_⟩
  · rw [MemBytes.readU32_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      MemBytes.readU32_writeU32_self]
  · rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) space (by omega),
      MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) space (by omega),
      SvmState.readU64_writeU64_same]
  · intro p revOff countOff tailOff
    unfold inSpanNat at revOff countOff tailOff
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ space (by omega)]

theorem retainsSlot (s : SvmState) (m base n rev x : Ptr) (id : UInt32)
    (h : Layout m base n) (lo : base.toNat ≤ x.toNat)
    (hi : x.toNat + 96 ≤ (endPtr base n).toNat) (pre : Empty s x id) :
    Empty (complete s m base n rev) x id := by
  have preserve := (header s m base n rev h).2.2.2
  obtain ⟨head,slots,tail,space⟩ := h
  have same (p : Ptr) (start : x.toNat ≤ p.toNat) (stop : p.toNat < x.toNat + 96) :
      (complete s m base n rev).mem p = s.mem p := by
    apply preserve <;> unfold inSpanNat <;> omega
  constructor
  · exact (MemBytes.readU32_of_mem_eq (by omega)
      (fun p a b => same p a (by omega))).trans pre.market
  · intro i limit
    have off := fieldOffset x (by omega) i limit
    exact (MemBytes.readU64_of_mem_eq (by omega)
      (fun p a b => same p (by omega) (by omega))).trans (pre.words i limit)
  · have off : (x+92).toNat = x.toNat + 92 :=
      u64_add_ofNat_toNat_noWrap (a := x) (k := 92) (by omega)
    exact (MemBytes.readU32_of_mem_eq (by omega)
      (fun p a b => same p (by omega) (by omega))).trans pre.orders

structure Inserted (s post : SvmState) (m base n target : Ptr) (idx : Nat) : Prop where
  next : (post.readU64 (m+101)).toNat = (s.readU64 (m+101)).toNat + 1
  count : (post.readU32 (m+150)).toNat = n.toNat + 1
  session : post.readU64 (endPtr base n) = 0
  slot : Empty post (loc base idx) target.toUInt32
  moved : ∀ p : Ptr, base.toNat + 96*(idx+1) ≤ p.toNat →
    p.toNat < (endPtr base n).toNat → post.mem p = s.mem (p-96)
  frame : ∀ p : Ptr, ¬ inSpanNat (m+101) 8 p → ¬ inSpanNat (m+150) 4 p →
    (p.toNat < (loc base idx).toNat ∨ (endPtr base n).toNat + 8 ≤ p.toNat) →
    post.mem p = s.mem p

theorem insertion (m market pid base n target : Ptr) (initial s : SvmState)
    (ready : prepare m market pid initial = .ok (base,n,target) s)
    (h : Layout m base n) {idx : Nat} (splitAt : Split s base n target idx) :
    match Transfer.next (s.readU64 (m+101)) with
    | none => ∃ scratch, Owner.attach m market pid initial = .err 6010 scratch
    | some _ => ∃ post, Owner.attach m market pid initial = .ok () post ∧
        Inserted s post m base n target idx := by
  obtain ⟨t,tr,eq⟩ := attachShift _ _ _ _ _ _ _ _ ready splitAt
  have count := splitAt.count
  have le := splitAt.le
  have startAt := locate _ splitAt.fits idx (by omega)
  have head := h.head
  have slots := h.slots
  have tail := h.tail
  have space := h.room
  let x := loc base idx
  let u := fresh t x target.toUInt32
  have bounds : x.toNat + 96 ≤ (endPtr base n).toNat := by unfold x; omega
  have low : base.toNat ≤ x.toNat := by unfold x; omega
  obtain ⟨new,off⟩ := newSlot t x target.toUInt32 (by omega)
  have same : (metadata u m base n).readU64 (m+101) = s.readU64 (m+101) := by
    unfold metadata
    rw [MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) (by omega) (by omega),
      MemBytes.readU64_writeU64_disj _ _ _ _ space (by omega) (by omega)]
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro p _ stop
    exact (off p (by unfold inSpanNat; omega)).trans (tr.kept p (by omega))
  rw [eq,finishStep,OwnerProof.bumpStep]
  rw [show (metadata (fresh t (base+96*UInt64.ofNat idx) target.toUInt32) m base n).readU64
    (m+101) = s.readU64 (m+101) from same]
  cases inc : Transfer.next (s.readU64 (m+101))
  · exact ⟨_,rfl⟩
  · next rev =>
    obtain ⟨hw,hc,hs,hf⟩ := header u m base n rev h
    refine ⟨complete u m base n rev,rfl,⟨?_,?_,hs,retainsSlot _ _ _ _ _ _ _ h low bounds new,?_,?_⟩⟩
    · rw [hw]; exact Transfer.next_iff.mp inc
    · rw [hc,UInt64.toNat_toUInt32,UInt64.toNat_add,UInt64.toNat_one]
      omega
    · intro p lo hi
      refine (hf p (by unfold inSpanNat; omega) (by unfold inSpanNat; omega)
        (by unfold inSpanNat; omega)).trans ?_
      have full : x.toNat = base.toNat + 96*idx := startAt
      exact (off p (by unfold inSpanNat; omega)).trans (tr.moved p lo (by omega))
    · intro p a b far
      refine (hf p a b (by unfold inSpanNat; omega)).trans ?_
      have full : x.toNat = base.toNat + 96*idx := startAt
      exact (off p (by unfold inSpanNat; omega)).trans (tr.kept p (by omega))

end Program.OwnerFresh
