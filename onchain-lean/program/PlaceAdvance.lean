import PlaceMovement

namespace Program.PlaceAdvance
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
variable {s : SvmState} {p r seq parent nonce : Ptr}

def written (s : SvmState) (p r seq parent nonce : Ptr) :=
  ((s.writeU64 (r+108) (seq+1)).writeU64 (p+101) (parent+1)).writeU64 (r+116) (nonce+1)

def Room (seq parent nonce : Ptr) :=
  seq.toNat+1 < 2^64 ∧ parent.toNat+1 < 2^64 ∧ nonce.toNat+1 < 2^64

theorem can (x : Ptr) : (x != 0xffffffffffffffff) = true ↔ x.toNat+1 < 2^64 := by
  have := x.toNat_lt
  rw [bne_iff_ne,ne_eq,← UInt64.toNat_inj,show (0xffffffffffffffff:Ptr).toNat = 2^64-1 by rfl]
  omega

theorem valid : (seq != 0xffffffffffffffff && parent != 0xffffffffffffffff &&
    nonce != 0xffffffffffffffff) = true ↔ Room seq parent nonce := by
  simp only [Bool.and_eq_true,can,and_assoc,Room]

theorem extra : PlaceExit.counters p r seq parent nonce false s = .err 6028 s := rfl

theorem exhausted (no : ¬Room seq parent nonce) :
    PlaceExit.counters p r seq parent nonce true s = .err 6010 s := by
  rw [PlaceExit.counters,Bool.eq_false_iff.mpr (mt valid.mp no)]
  rfl

theorem advance (ok : Room seq parent nonce) :
    PlaceExit.counters p r seq parent nonce true s = .ok () (written s p r seq parent nonce) := by
  rw [PlaceExit.counters,valid.mpr ok]
  rfl

structure Changed (s t : SvmState) (p r seq parent nonce : Ptr) : Prop where
  margin : (t.readU64 (p+101)).toNat = parent.toNat+1
  execution : (t.readU64 (r+108)).toNat = seq.toNat+1
  order : (t.readU64 (r+116)).toNat = nonce.toNat+1
  quiet : traceOf t = traceOf s
  frame : ∀ z : Ptr, (z.toNat < p.toNat+101 ∨ p.toNat+109 ≤ z.toNat) →
    (z.toNat < r.toNat+108 ∨ r.toNat+124 ≤ z.toNat) → t.mem z = s.mem z

theorem exactWrites (ok : Room seq parent nonce) (apart : p.toNat+109 ≤ r.toNat)
    (fit : r.toNat+124 ≤ 2^64) :
    Changed s (written s p r seq parent nonce) p r seq parent nonce := by
  have m : (p+101).toNat = p.toNat+101 := u64_add_ofNat_toNat_noWrap (k := 101) (by omega)
  have a : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k := 108) (by omega)
  have b : (r+116).toNat = r.toNat+116 := u64_add_ofNat_toNat_noWrap (k := 116) (by omega)
  obtain ⟨u,v,w⟩ := ok
  let x := s.writeU64 (r+108) (seq+1)
  let y := x.writeU64 (p+101) (parent+1)
  let t := y.writeU64 (r+116) (nonce+1)
  have ma : t.readU64 (p+101) = y.readU64 (p+101) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro z lo hi
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have entry : t.readU64 (r+108) = x.readU64 (r+108) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro z lo hi
    exact (MemBytes.writeU64_mem_outside y (r+116) z (nonce+1) (by omega) (by omega)).trans
      (MemBytes.writeU64_mem_outside x (p+101) z (parent+1) (by omega) (by omega))
  change Changed s t _ _ _ _ _
  constructor
  · rw [ma,show y.readU64 (p+101) = parent+1 from MemBytes.readU64_writeU64_self ..]
    exact u64_add_toNat_noWrap v
  · rw [entry,show x.readU64 (r+108) = seq+1 from MemBytes.readU64_writeU64_self ..]
    exact u64_add_toNat_noWrap u
  · rw [show t.readU64 (r+116) = nonce+1 from MemBytes.readU64_writeU64_self ..]
    exact u64_add_toNat_noWrap w
  · rfl
  · intro z left right
    exact (MemBytes.writeU64_mem_outside y (r+116) z (nonce+1) (by omega) (by omega)).trans
      ((MemBytes.writeU64_mem_outside x (p+101) z (parent+1) (by omega) (by omega)).trans
       (MemBytes.writeU64_mem_outside s (r+108) z (seq+1) (by omega) (by omega)))

end Program.PlaceAdvance
