import OwnerBytes
import GovernRole

/-! Descending movement of live cross slots. Cursor and indices count
slots. Memory spans count bytes. The account provides space for 16 slots. -/
namespace Program.OwnerScan
open LeanSVM LeanSVM.Verify OwnerBytes

abbrev loc (base : Ptr) (i : Nat) : Ptr := base + 96 * UInt64.ofNat i
def Fits (base : Ptr) := base.toNat + 16*96 ≤ 2^64

theorem locate (base : Ptr) (h : Fits base) (i : Nat) (hi : i < 16) :
    (loc base i).toNat = base.toNat + 96*i := by
  unfold Fits at h
  rw [loc,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_ofNat',
    show (96:UInt64).toNat = 96 by rfl,Nat.mod_eq_of_lt (by omega : i < 2^64),
    Nat.mod_eq_of_lt (by omega : 96*i < 2^64),Nat.mod_eq_of_lt (by omega)]

theorem afterLoc (base : Ptr) (h : Fits base) (i : Nat) (hi : i < 15) :
    (loc base i + 96).toNat = base.toNat + 96*(i+1) := by
  rw [UInt64.toNat_add,locate base h i (by omega),show (96:UInt64).toNat = 96 by rfl]
  unfold Fits at h
  omega

theorem room (base : Ptr) (h : Fits base) (i : Nat) (hi : i < 15) :
    Span (loc base i+96) (loc base i) 96 := by
  have one := locate base h i (by omega)
  have two := afterLoc base h i hi
  unfold Fits at h
  constructor <;> rw [show (96:UInt64).toNat = 96 by rfl] <;> omega

structure Track (s t : SvmState) (base : Ptr) (first n : Nat) : Prop where
  kept : ∀ x : Ptr, x.toNat < base.toNat + 96*(first+1) ∨ base.toNat + 96*(n+1) ≤ x.toNat →
    t.mem x = s.mem x
  moved : ∀ x : Ptr, base.toNat + 96*(first+1) ≤ x.toNat → x.toNat < base.toNat + 96*(n+1) →
    t.mem x = s.mem (x-96)

theorem start (s : SvmState) (base : Ptr) (n : Nat) : Track s s base n n :=
  ⟨fun _ _ => rfl,fun _ lo hi => False.elim (by omega)⟩

theorem original {s t : SvmState} {base : Ptr} {first n : Nat} (h : Fits base)
    (tr : Track s t base first n) (i : Nat) (hi : i < 15) (le : i ≤ first) :
    t.readU32 (loc base i) = s.readU32 (loc base i) := by
  have locEq := locate base h i (by omega)
  unfold Fits at h
  apply MemBytes.readU32_of_mem_eq (by omega)
  exact fun x _ xhi => tr.kept x (by omega)

theorem roll {s t : SvmState} {base : Ptr} {i n : Nat}
    (h : Fits base) (hi : i < n) (bound : n ≤ 15) (tr : Track s t base (i+1) n) :
    Track s (afterCopy t (loc base i+96) (loc base i) 96) base i n := by
  have one := locate base h i (by omega)
  have two := afterLoc base h i (by omega)
  have space := room base h i (by omega)
  unfold Fits at h
  have same (x : Ptr) (no : ¬ inSpanNat (loc base i+96) 96 x) :
      (afterCopy t (loc base i+96) (loc base i) 96).mem x = t.mem x := outside _ _ _ _ space x no
  constructor
  · intro x hx
    rw [same x (by unfold inSpanNat; omega)]
    exact tr.kept x (by omega)
  · intro x lo high
    by_cases later : base.toNat + 96*(i+2) ≤ x.toNat
    · rw [same x (by unfold inSpanNat; omega)]
      exact tr.moved x later high
    let j := x.toNat - (loc base i+96).toNat
    have hj : j < 96 := by unfold j; omega
    have addr : loc base i+96+UInt64.ofNat j = x := by
      apply UInt64.toNat_inj.mp
      rw [u64_add_ofNat_toNat_noWrap (by omega)]
      unfold j; omega
    have back : loc base i + UInt64.ofNat j = x-96 := by rw [← addr]; grind
    conv => lhs; rw [← addr]
    rw [inside _ _ _ 96 j hj,back]
    apply tr.kept
    left
    rw [u64_sub_toNat_noWrap (by rw [show (96:UInt64).toNat = 96 by rfl]; omega),
      show (96:UInt64).toNat = 96 by rfl]
    omega

def scan (base n target : Ptr) : Nat → Ptr → SolanaM Ptr
  | 0,pos => pure pos
  | k+1,pos => do
    let next ← Owner.shift base n target pos (UInt64.ofNat k)
    scan base n target k next

theorem unused (s : SvmState) (base n target pos : Ptr) (k : Nat)
    (count : n.toNat ≤ k) (bound : k ≤ 15) :
    scan base n target k pos s = scan base n target n.toNat pos s := by
  induction k with
  | zero =>
    rw [show n.toNat = 0 by omega]
  | succ k ih =>
    by_cases eq : n.toNat = k+1
    · rw [eq]
    have skip : n ≤ UInt64.ofNat k := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      omega
    have leaf : Owner.shift base n target pos (UInt64.ofNat k) s = .ok pos s := by
      simp only [Owner.shift,skip,ite_true]
      rfl
    rw [scan]
    simp only [Bind.bind,SolanaM.bind,leaf]
    exact ih (by omega) (by omega)

structure Split (s : SvmState) (base n target : Ptr) (atSlot : Nat) : Prop where
  fits : Fits base
  count : n.toNat ≤ 15
  le : atSlot ≤ n.toNat
  before : ∀ i, i < atSlot → (s.readU32 (loc base i)).toUInt64 < target
  after : ∀ i, atSlot ≤ i → i < n.toNat → target < (s.readU32 (loc base i)).toUInt64

theorem walked {s : SvmState} {base n target : Ptr} {idx : Nat} (h : Split s base n target idx)
    (k : Nat) (limit : k ≤ n.toNat) (t : SvmState) (tr : Track s t base (max k idx) n.toNat) :
    ∃ post, scan base n target k (UInt64.ofNat (max k idx)) t =
      .ok (UInt64.ofNat idx) post ∧ Track s post base idx n.toNat := by
  induction k generalizing t with
  | zero =>
    rw [Nat.zero_max] at tr ⊢
    exact ⟨t,rfl,tr⟩
  | succ k ih =>
    have bound := h.count
    have live : UInt64.ofNat k < n := by
      rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      exact limit
    have active : ¬ n ≤ UInt64.ofNat k := by
      rw [UInt64.le_iff_toNat_le]
      rw [UInt64.lt_iff_toNat_lt] at live
      omega
    have same := original h.fits tr k (by omega) (by omega)
    have step := shiftStep t base n target (UInt64.ofNat (max (k+1) idx)) (UInt64.ofNat k)
      (fun _ => room base h.fits k (by omega))
    simp only [loc] at same
    simp only [active,ite_false,same] at step
    rw [scan]
    simp only [Bind.bind,SolanaM.bind,step]
    by_cases earlier : k < idx
    · have old := h.before k earlier
      have neq : (s.readU32 (loc base k)).toUInt64 ≠ target := by
        rw [UInt64.lt_iff_toNat_lt] at old
        rw [Ne,← UInt64.toNat_inj]; omega
      unfold loc at old neq
      simp only [neq,ite_false,old,ite_true]
      rw [show max (k+1) idx = max k idx by omega] at tr ⊢
      exact ih (by omega) t tr
    · have later := h.after k (by omega) limit
      rw [UInt64.lt_iff_toNat_lt] at later
      have neq : (s.readU32 (loc base k)).toUInt64 ≠ target := by rw [Ne,← UInt64.toNat_inj]; omega
      have no : ¬ (s.readU32 (loc base k)).toUInt64 < target := by rw [UInt64.lt_iff_toNat_lt]; omega
      unfold loc at neq no
      simp only [neq,no,ite_false]
      rw [Nat.max_eq_left (by omega : idx ≤ k+1)] at tr
      have next := roll h.fits limit bound tr
      have advance := ih (by omega) _ (show Track s _ base (max k idx) _ from
        by rw [Nat.max_eq_left (by omega : idx ≤ k)]; exact next)
      rw [Nat.max_eq_left (by omega : idx ≤ k)] at advance
      exact advance

theorem scanAll {s : SvmState} {base n target : Ptr} {idx : Nat}
    (h : Split s base n target idx) :
    ∃ post, scan base n target 15 n s = .ok (UInt64.ofNat idx) post ∧ Track s post base idx n.toNat := by
  rw [unused s _ _ _ _ _ h.count (by decide)]
  have endEq := walked h n.toNat (Nat.le_refl _) s (by rw [Nat.max_eq_left h.le]; exact start _ _ _)
  rw [Nat.max_eq_left h.le,UInt64.ofNat_toNat] at endEq
  exact endEq

open Program.Owner

def prepare (m market pid : Ptr) : SolanaM (Ptr × Ptr × Ptr) := do
  requireNonDup market
  requireKeyEq (AccountView.ownerPtr market) pid
  check ((← AccountView.dataLen market) == 83)
  let a := AccountView.dataPtr market
  check ((← loadU64 a 0) == 0x9ac6e30037d5bedb)
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf + 48) 6
  seed buf 16 (a + 42) 4
  seed buf 32 (a + 9) 1
  check ((← createProgramAddress buf 3 pid (buf + 56)) == 0)
  requireKeyEq (buf + 56) (AccountView.keyPtr market)
  SolanaM.require ((← loadU8 m 78) == 1 && (← loadU8 a 8) == 7 && (← loadU8 a 46) == 1) 6006
  requireKeyEq (a + 10) (m + 10) 6006
  let n := (← loadU32 m 150).toUInt64
  check (n <= 16)
  let base := m + 154
  SolanaM.require ((← loadU64 base (96*n)) == 0) 6042
  SolanaM.require (n < 16) 6011
  let target := (← loadU32 a 42).toUInt64
  return (base,n,target)

def finish (m base n target pos : Ptr) : SolanaM Unit := do
  let x := base + 96 * pos
  storeU32 x 0 target.toUInt32
  storeU64 x 4 0
  storeU64 x 12 0
  storeU64 x 20 0
  storeU64 x 28 0
  storeU64 x 36 0
  storeU64 x 44 0
  storeU64 x 52 0
  storeU64 x 60 0
  storeU64 x 68 0
  storeU64 x 76 1
  storeU64 x 84 0
  storeU32 x 92 0
  storeU64 base (96*(n+1)) 0
  storeU32 m 150 (n+1).toUInt32
  bump m 101

theorem pureBind {α β : Type} (x : α) (f : α → SolanaM β) : (pure x >>= f) = f x := rfl

theorem attachEq (m market pid : Ptr) :
    Owner.attach m market pid = (do
      let (base,n,target) ← prepare m market pid
      let pos ← scan base n target 15 n
      finish m base n target pos : SolanaM Unit) := by
  simp only [prepare,scan,GovernRole.assoc,pureBind]
  rfl

theorem attachShift (m market pid base n target : Ptr) (initial s : SvmState)
    (ready : prepare m market pid initial = .ok (base,n,target) s)
    {idx : Nat} (h : Split s base n target idx) :
    ∃ t, Track s t base idx n.toNat ∧
      Owner.attach m market pid initial = finish m base n target (UInt64.ofNat idx) t := by
  obtain ⟨t,move,keep⟩ := scanAll h
  refine ⟨t,keep,?_⟩
  rw [attachEq]
  simp only [Bind.bind,SolanaM.bind,ready,move]

theorem duplicate (s : SvmState) (base n target : Ptr) (h : Fits base) (bound : n.toNat ≤ 15)
    (idx : Nat) (same : (s.readU32 (loc base idx)).toUInt64 = target)
    (k : Nat) (later : idx < k) (count : k ≤ n.toNat) (pos : Ptr) (t : SvmState)
    (kept : ∀ p : Ptr, p.toNat < base.toNat + 96*k → t.mem p = s.mem p) :
    ∃ u, scan base n target k pos t = .err 6007 u := by
  induction k generalizing pos t with
  | zero => omega
  | succ k ih =>
    have active : ¬ n ≤ UInt64.ofNat k := by
      rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      omega
    have place := locate base h k (by omega)
    have keep := room base h k (by omega)
    have read : t.readU32 (loc base k) = s.readU32 (loc base k) := by
      have limit : base.toNat + 16*96 ≤ 2^64 := h
      apply MemBytes.readU32_of_mem_eq (by omega)
      exact fun p _ hi => kept p (by omega)
    rw [scan]
    have step := shiftStep t base n target pos (UInt64.ofNat k) (fun _ => keep)
    unfold loc at read
    simp only [active,ite_false,read] at step
    simp only [Bind.bind,SolanaM.bind,step]
    by_cases found : (s.readU32 (loc base k)).toUInt64 = target
    · unfold loc at found
      simp only [found,ite_true]; exact ⟨t,rfl⟩
    have lt : idx < k := by
      have : idx ≠ k := fun eq => found (eq ▸ same)
      omega
    unfold loc at found
    simp only [found,ite_false]
    by_cases early : (s.readU32 (base+96*UInt64.ofNat k)).toUInt64 < target
    · rw [ite_eq_left early]; exact ih lt (by omega) pos t (fun p lo => kept p (by omega))
    · rw [ite_eq_right early]
      apply ih lt (by omega)
      intro p lo
      have val := afterLoc base h k (by omega)
      rw [outside _ _ _ _ keep _ (by unfold inSpanNat; omega)]
      exact kept p (by omega)

theorem rejectDuplicate (m market pid base n target : Ptr) (initial s : SvmState)
    (ready : prepare m market pid initial = .ok (base,n,target) s)
    (h : Fits base) (bound : n.toNat ≤ 15) (idx : Nat) (live : idx < n.toNat)
    (same : (s.readU32 (loc base idx)).toUInt64 = target) :
    ∃ u, Owner.attach m market pid initial = .err 6007 u := by
  obtain ⟨u,err⟩ := duplicate s base n target h bound idx same n.toNat live (Nat.le_refl _) n s
    (fun _ _ => rfl)
  rw [attachEq]
  simp only [Bind.bind,SolanaM.bind,ready,unused s base n target n 15 bound (by decide),err]
  exact ⟨u,rfl⟩

end Program.OwnerScan
