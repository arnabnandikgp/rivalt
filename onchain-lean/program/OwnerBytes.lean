import GovernProof
import LeanSVM.Verify.MemBytes
import LeanSVM.Verify.Cpi

/-! Effects of the non-overlapping copies in delegation and cross attachment. -/
namespace Program.OwnerBytes
open LeanSVM LeanSVM.Verify Venue

structure Span (dst src n : Ptr) : Prop where
  toFit : dst.toNat + n.toNat ≤ 2^64
  fromFit : src.toNat + n.toNat ≤ 2^64
  apart : dst.toNat + n.toNat ≤ src.toNat ∨ src.toNat + n.toNat ≤ dst.toNat

def afterCopy (s : SvmState) (dst src n : Ptr) : SvmState :=
  {s with mem := memCopyBytes s.mem dst src n.toNat}

theorem copyStep (s : SvmState) (dst src n : Ptr) (h : Span dst src n) :
    memcpy dst src n s = .ok () (afterCopy s dst src n) := by
  have sep : (dst.toNat + n.toNat ≤ src.toNat || src.toNat + n.toNat ≤ dst.toNat) = true := by
    simp only [Bool.or_eq_true,decide_eq_true_eq]; exact h.apart
  simp only [memcpy,sysMemcpy,afterCopy,sep,decide_eq_true h.toFit,decide_eq_true h.fromFit,
    Bool.not_true,Bool.and_false,Bool.false_eq_true,ite_false,Bool.and_true,ite_true]

theorem inside (s : SvmState) (dst src n : Ptr) (i : Nat) (hi : i < n.toNat) :
    (afterCopy s dst src n).mem (dst+UInt64.ofNat i) = s.mem (src+UInt64.ofNat i) := by
  have sub : dst + UInt64.ofNat i - dst = UInt64.ofNat i := by grind
  have := n.toNat_lt
  simp only [afterCopy,memCopyBytes,sub,UInt64.toNat_ofNat',Nat.mod_eq_of_lt
    (show i < 2^64 by omega),ite_eq_left hi]

theorem outside (s : SvmState) (dst src n : Ptr) (h : Span dst src n)
    (p : Ptr) (no : ¬ inSpanNat dst n.toNat p) :
    (afterCopy s dst src n).mem p = s.mem p :=
  memCopyBytes_outside _ _ _ _ _ h.toFit no

structure DelegateLayout (m ix : Ptr) : Prop where
  span : Span (m+109) (ix+8) 41
  order : (m+101).toNat + 8 = (m+109).toNat
  source : (m+101).toNat + 8 ≤ (ix+8).toNat ∨ (ix+8).toNat + 41 ≤ (m+101).toNat

theorem delegateStep (s : SvmState) (m ix : Ptr) (valid : Bool) (h : DelegateLayout m ix) :
    OwnerDelegate.authorize m ix valid s =
      if valid then
        match Transfer.next (s.readU64 (m+101)) with
        | some w => .ok () (afterCopy (s.writeU64 (m+101) w) (m+109) (ix+8) 41)
        | none => .err 6010 s
      else .err 6001 s := by
  rw [OwnerDelegate.saveStep]
  simp only [copyStep _ _ _ _ h.span]
  rfl

theorem delegateReadback (s : SvmState) (m ix : Ptr) (valid : Bool) (h : DelegateLayout m ix)
    {post : SvmState} (ok : OwnerDelegate.authorize m ix valid s = .ok () post) :
    valid = true ∧ (post.readU64 (m+101)).toNat = (s.readU64 (m+101)).toNat + 1 ∧
    (∀ i : Nat, i < 41 → post.mem (m+109+UInt64.ofNat i) = s.mem (ix+8+UInt64.ofNat i)) ∧
    (∀ p, ¬ inSpanNat (m+101) 49 p → post.mem p = s.mem p) := by
  rw [delegateStep _ _ _ _ h] at ok
  split at ok
  · rename_i legal
    split at ok
    · next w next =>
      cases ok
      have ord := h.order
      have lim : (m+101).toNat + 8 ≤ 2^64 := by have := (m+109).toNat_lt; omega
      have keep : (afterCopy (s.writeU64 (m+101) w) (m+109) (ix+8) 41).readU64 (m+101) =
          (s.writeU64 (m+101) w).readU64 (m+101) := by
        apply MemBytes.readU64_of_mem_eq lim
        intro p lo hi
        apply outside _ _ _ _ h.span
        unfold inSpanNat
        omega
      rw [keep,SvmState.readU64_writeU64_same]
      refine ⟨legal,Transfer.next_iff.mp next,?_,?_⟩
      · intro i hi
        have src := h.source
        have fit : (ix+8).toNat + 41 ≤ 2^64 := h.span.fromFit
        have val : (ix+8+UInt64.ofNat i).toNat = (ix+8).toNat + i :=
          u64_add_ofNat_toNat_noWrap (by omega)
        rw [inside _ _ _ 41 i hi,MemBytes.writeU64_mem_outside _ _ _ _ lim (by omega)]
      · intro p no
        unfold inSpanNat at no
        have outsideDst : ¬ inSpanNat (m+109) 41 p := by unfold inSpanNat; omega
        rw [outside _ _ _ _ h.span _ outsideDst,MemBytes.writeU64_mem_outside _ _ _ _ lim (by omega)]
    · contradiction
  · contradiction

theorem shiftStep (s : SvmState) (base n target pos i : Ptr)
    (space : i < n → Span (base+96*i+96) (base+96*i) 96) :
    Owner.shift base n target pos i s =
      let x := base + 96*i
      let id := (s.readU32 x).toUInt64
      if n ≤ i then .ok pos s
      else if id = target then .err 6007 s
      else if id < target then .ok pos s
      else .ok i (afterCopy s (x+96) x 96) := by
  by_cases skip : n ≤ i
  · simp only [Owner.shift,skip,ite_true]
    rfl
  have h := space (by rw [UInt64.le_iff_toNat_le] at skip; rw [UInt64.lt_iff_toNat_lt]; omega)
  simp only [Owner.shift,skip,ite_false,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,
    UInt64.add_zero,SolanaM.require,bne_iff_ne]
  by_cases same : (s.readU32 (base+96*i)).toUInt64 = target
  · simp only [same,Ne,not_true_eq_false,ite_false,ite_true,SolanaM.fail]
  · simp only [same,ite_false,Ne,not_false_eq_true,ite_true,SolanaM.pure]
    split
    · rfl
    · simp only [SolanaM.bind,copyStep _ _ _ _ h]
      rfl

theorem shiftReadback (s : SvmState) (base n target pos i : Ptr) (live : i < n)
    (space : Span (base+96*i+96) (base+96*i) 96)
    (later : target < (s.readU32 (base+96*i)).toUInt64) :
    ∃ post, Owner.shift base n target pos i s = .ok i post ∧
      (∀ j : Nat, j < 96 → post.mem (base+96*i+96+UInt64.ofNat j) =
        s.mem (base+96*i+UInt64.ofNat j)) ∧
      ∀ p, ¬ inSpanNat (base+96*i+96) 96 p → post.mem p = s.mem p := by
  rw [shiftStep _ _ _ _ _ _ (fun _ => space)]
  rw [UInt64.lt_iff_toNat_lt] at later live
  have neq : (s.readU32 (base+96*i)).toUInt64 ≠ target := by rw [Ne,← UInt64.toNat_inj]; omega
  have no : ¬ (s.readU32 (base+96*i)).toUInt64 < target := by rw [UInt64.lt_iff_toNat_lt]; omega
  simp only [show ¬ n ≤ i by rw [UInt64.le_iff_toNat_le]; omega,neq,no,ite_false]
  exact ⟨_,rfl,fun j hj => inside _ _ _ 96 j hj,outside _ _ _ _ space⟩

end Program.OwnerBytes
