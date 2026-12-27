import CustodyWalk

/-! Preserve the serialized input predicate across settlement. It describes the
headers, account count and instruction length. Account data can change. -/
set_option autoImplicit false
namespace Pilot.CustodyFrame
open LeanSVM LeanSVM.Verify Pilot.Custody Pilot.CustodyWalk

private theorem slotFrame {s t : SvmState} {p : Ptr} {a : SerializedAccSpec}
    (ok : ValidAccSlot s p a) (room : p.toNat + a.stride.toNat < 2^64)
    (same : ∀ x : Ptr, p.toNat ≤ x.toNat → x.toNat < p.toNat + a.stride.toNat →
      x.toNat < p.toNat + 88 → t.mem x = s.mem x) : ValidAccSlot t p a := by
  have eight : (8 : UInt64).toNat = 8 := rfl
  have key : (32 : UInt64).toNat = 32 := rfl
  cases dup : a.isDup with
  | true =>
    have len : a.stride = 8 := by simp [SerializedAccSpec.stride, dup]
    rw [len] at same
    have eq : t.readU8 p = s.readU8 p := same p (by omega) (by omega) (by omega)
    simpa only [ValidAccSlot, dup, ↓reduceIte, eq] using ok
  | false =>
    simp only [ValidAccSlot, dup, Bool.false_eq_true, ↓reduceIte] at ok ⊢
    have full : 88 ≤ a.stride.toNat := by
      have bound := (accStride_bounds a.dataLen ok.2.2.2.2.2.2.2.2).1
      simp only [SerializedAccSpec.stride, dup, Bool.false_eq_true, ↓reduceIte]
      omega
    have same8 (o : Ptr) (lo : o.toNat < 88) :
        t.readU8 (p + o) = s.readU8 (p + o) := by
      have add := u64_add_toNat_noWrap (a := p) (b := o) (by omega)
      exact same _ (by omega) (by omega) (by omega)
    have same64 (o : Ptr) (lo : o.toNat ≤ 80) :
        t.readU64 (p + o) = s.readU64 (p + o) := by
      have add := u64_add_toNat_noWrap (a := p) (b := o) (by omega)
      apply readU64_eq_of_memEqRange (by omega)
      intro x hx
      unfold inSpan at hx
      exact same _ (by omega) (by omega) (by omega)
    have keys (o : Ptr) (lo : o.toNat ≤ 56) :
        readPubkey t (p + o) = readPubkey s (p + o) := by
      have add := u64_add_toNat_noWrap (a := p) (b := o) (by omega)
      apply readPubkey_eq_of_memEqRange (by omega)
      intro x hx
      unfold inSpan at hx
      exact same _ (by omega) (by omega) (by omega)
    have marker : t.readU8 p = s.readU8 p := same p (by omega) (by omega) (by omega)
    rw [marker, same8 ABI.accIsSignerOffset (by decide), same8 ABI.accIsWritableOffset (by decide),
        same8 ABI.accIsExecutableOffset (by decide),
        AccountView.keyPtr, AccountView.ownerPtr, keys ABI.accKeyOffset (by decide), keys ABI.accOwnerOffset (by decide),
        same64 ABI.accLamportsOffset (by decide), same64 ABI.accDataLenOffset (by decide)]
    exact ok

variable {s : SvmState} {input ixLen : Ptr} {accs : List SerializedAccSpec}

private theorem dataWord {i : Nat} {p : Ptr} (v : UInt64)
    (h : ValidSerializedInput s input accs ixLen) (hi : i < accs.length)
    (lo : (accPtr input accs i).toNat + 88 ≤ p.toNat)
    (endAt : p.toNat + 8 ≤ (accPtr input accs i).toNat + (accs[i]'hi).stride.toNat) :
    ValidSerializedInput (s.writeU64 p v) input accs ixLen := by
  have eight : (8 : UInt64).toNat = 8 := rfl
  have total := h.noWrap
  have base := h.accPtr_toNat (Nat.le_of_lt hi)
  have extent := accOffsetNat_add_stride_le_total hi
  have room : p.toNat + 8 ≤ 2^64 := by omega
  refine { h with numAccsEq := ?count, ixLenEq := ?last, slotsValid := ?slots }
  case count =>
    rw [readU64_writeU64_disjoint_span _ _ _ _ room (by omega)
        (by unfold spansDisjoint; omega), h.numAccsEq]
  case last =>
    have last : (afterAccsPtr input accs).toNat = input.toNat + 8 + totalAccsBytes accs :=
      h.accPtr_toNat (Nat.le_refl _)
    rw [readU64_writeU64_disjoint_span _ _ _ _ room (by omega)
        (by unfold spansDisjoint; omega), h.ixLenEq]
  case slots =>
    intro j hj
    have start := h.accPtr_toNat (Nat.le_of_lt hj)
    have span := accOffsetNat_add_stride_le_total hj
    apply slotFrame (h.slotsValid j hj) (by omega)
    intro x left right hdr
    apply mem_writeU64_outside_span _ _ _ _ room
    unfold inSpan
    by_cases same : i = j
    · subst j
      omega
    · have apart := h.slots_disjoint hi hj same
      unfold spansDisjoint at apart
      omega

private theorem shape {i : Nat} (h : ValidSerializedInput s input accs ixLen)
    (hi : i < accs.length) {pid size tag data : Ptr} {t : SvmState}
    (run : record (accPtr input accs i) pid size tag s = .ok data t) :
    (accs[i]'hi).isDup = false ∧ (accs[i]'hi).dataLen = size := by
  simp [record, check, AccountView.requireNonDup, AccountView.dataLen,
    bind_ok_iff, require_ok_iff, pubkeyEq_ok_iff, LoopAuto.map_ok_iff] at run
  obtain ⟨_, _, ⟨rfl, rfl⟩, _, ⟨marker, rfl⟩, _, ⟨_, rfl⟩, _, _, ⟨rfl, rfl⟩, _,
    ⟨len, _⟩, _⟩ := run
  have hdr := h.slotsValid i hi
  unfold ValidAccSlot at hdr
  split at hdr
  · exact False.elim (hdr.2 (hdr.1.symm.trans marker))
  · rename_i nd
    exact ⟨Bool.eq_false_iff.mpr nd, hdr.2.2.2.2.2.2.2.1.symm.trans len⟩

private theorem storeAt {i : Nat} (h : ValidSerializedInput s input accs ixLen)
    (hi : i < accs.length) (full : (accs[i]'hi).isDup = false)
    (off : Nat) (v : UInt64) (fits : off + 8 ≤ (accs[i]'hi).dataLen.toNat) :
    ValidSerializedInput
      (s.writeU64 (AccountView.dataPtr (accPtr input accs i) + UInt64.ofNat off) v)
      input accs ixLen := by
  have base := h.accPtr_toNat (Nat.le_of_lt hi)
  have total := h.noWrap
  have span := accOffsetNat_add_stride_le_total hi
  have hdr := h.slotsValid i hi
  simp only [ValidAccSlot, full, Bool.false_eq_true, ↓reduceIte] at hdr
  have data : 88 + (accs[i]'hi).dataLen.toNat ≤ (accs[i]'hi).stride.toNat := by
    have bound := (accStride_bounds _ hdr.2.2.2.2.2.2.2.2).1
    simp only [SerializedAccSpec.stride, full, Bool.false_eq_true, ↓reduceIte]
    omega
  have head : ABI.accDataOffset.toNat = 88 := rfl
  have loc : (AccountView.dataPtr (accPtr input accs i) + UInt64.ofNat off).toNat =
      (accPtr input accs i).toNat + 88 + off := by
    unfold AccountView.dataPtr
    have start := u64_add_toNat_noWrap (a := accPtr input accs i)
      (b := ABI.accDataOffset) (by omega)
    rw [u64_add_ofNat_toNat_noWrap (by omega), start, head]
  exact dataWord v h hi (by omega) (by omega)

def crossSlot (input : Ptr) (accs : List SerializedAccSpec) (i : Nat) : Ptr :=
  AccountView.dataPtr (accPtr input accs 2) + UInt64.ofNat (154 + 96 * i)

/-- For the real successful settlement helper, derive the shard address and
size from its reads. Check both halves of the slot debt and both shard words
against the declared payload lengths. The last shard write ends at byte 88. -/
theorem settleFrame {i : Nat} {pid domain : Ptr} {t : SvmState}
    (valid : ValidSerializedInput s input accs ixLen)
    (hm : 2 < accs.length) (margin : (accs[2]'hm).isDup = false ∧ (accs[2]'hm).dataLen = 1698)
    (limit : i < 16) (inside : index i + 3 ≤ accs.length)
    (start : cursor input i = accPtr input accs (index i))
    (run : settle (cursor input i) (crossSlot input accs i) pid domain (UInt64.ofNat i) s =
      .ok () t) : ValidSerializedInput t input accs ixLen := by
  have reads := settleReads run
  have shard := (advance valid inside start reads).2.1
  obtain ⟨_, _, _, u, v, _, a, b, c⟩ := reads
  have hu := (readStep a).1
  subst u
  have hv := (readStep b).1
  subst v
  rw [shard] at c
  have hp : index i + 2 < accs.length := inside
  have pool := shape valid hp c
  have first := storeAt valid hm margin.1 (154 + 96 * i + 44) 0 (by
    rw [margin.2]; change _ ≤ 1698; omega)
  have secondWord := storeAt first hm margin.1 (154 + 96 * i + 52) 0 (by
    rw [margin.2]; change _ ≤ 1698; omega)
  have thirdWord := storeAt secondWord hp pool.1 48 1000000000000 (by rw [pool.2]; decide)
  have last := (settleWrites run).2
  rw [last, collected, shard, crossSlot]
  simp only [UInt64.ofNat_add, UInt64.add_assoc] at thirdWord ⊢
  exact storeAt thirdWord hp pool.1 80 _ (by rw [pool.2]; decide)

private theorem scratchWord {p : Ptr} (v : UInt64)
    (h : ValidSerializedInput s input accs ixLen) (below : p.toNat + 8 ≤ input.toNat) :
    ValidSerializedInput (s.writeU64 p v) input accs ixLen := by
  have eight : (8 : UInt64).toNat = 8 := rfl
  have total := h.noWrap
  have room : p.toNat + 8 ≤ 2^64 := by omega
  refine { h with numAccsEq := ?count, ixLenEq := ?last, slotsValid := ?slots }
  case count =>
    rw [readU64_writeU64_disjoint_span _ _ _ _ room (by omega)
        (by unfold spansDisjoint; omega), h.numAccsEq]
  case last =>
    have last : (afterAccsPtr input accs).toNat = input.toNat + 8 + totalAccsBytes accs :=
      h.accPtr_toNat (Nat.le_refl _)
    rw [readU64_writeU64_disjoint_span _ _ _ _ room (by omega)
        (by unfold spansDisjoint; omega), h.ixLenEq]
  case slots =>
    intro j hj
    have start := h.accPtr_toNat (Nat.le_of_lt hj)
    have span := accOffsetNat_add_stride_le_total hj
    apply slotFrame (h.slotsValid j hj) (by omega)
    intro x left _ _
    apply mem_writeU64_outside_span _ _ _ _ room
    unfold inSpan
    omega

/-- One successful settle call per occupied slot, in order, with one scratch
write between calls. The address argument is independent of the context
words. A caller must separately prove their interpretation. -/
structure Series (input ctx : Ptr) (accs : List SerializedAccSpec) (n : Nat)
    (states : Nat → SvmState) : Prop where
  limit : n ≤ 16
  count : accs.length = 9 + 3 * n
  initial : ValidSerializedInput (states 0) input accs 16
  marginIndex : 2 < accs.length
  margin : (accs[2]'marginIndex).isDup = false ∧ (accs[2]'marginIndex).dataLen = 1698
  start : AccountView.nextCursor (accPtr input accs 8) (states 0) =
    .ok (input + portfolioStart) (states 0)
  below : (ctx + 40).toNat + 8 ≤ input.toNat
  steps : ∀ i, i < n → ∃ pid domain t v,
    settle (cursor input i) (crossSlot input accs i) pid domain (UInt64.ofNat i) (states i) =
      .ok () t ∧ states (i + 1) = t.writeU64 (ctx + 40) v

variable {ctx : Ptr} {n : Nat} {states : Nat → SvmState}

/-- Only the initial serialization is assumed. Every later header check
follows from the ordered writes extracted from the successful calls. -/
theorem preserved (h : Series input ctx accs n states) (i : Nat) (le : i ≤ n) :
    ValidSerializedInput (states i) input accs 16 ∧
    cursor input i = accPtr input accs (index i) := by
  have len := h.count
  induction i with
  | zero =>
    have step := h.start
    rw [h.initial.nextCursor_at (by omega)] at step
    exact ⟨h.initial, by simpa [cursor, index] using (SvmStep.ok.inj step).1.symm⟩
  | succ i ih =>
    obtain ⟨valid, start⟩ := ih (by omega)
    obtain ⟨pid, domain, t, v, call, update⟩ := h.steps i le
    have inside : index i + 3 ≤ accs.length := by unfold index; omega
    have next := (advance valid inside start (settleReads call)).2.2
    have bound := h.limit
    have applied := settleFrame valid h.marginIndex h.margin (by omega) inside start call
    rw [update]
    exact ⟨scratchWord v applied h.below, next⟩

theorem trace (h : Series input ctx accs n states) : Trace input accs n := by
  refine ⟨h.limit, h.count, ⟨_, h.initial, h.start⟩, ?_⟩
  intro i lt
  obtain ⟨pid, domain, t, _, call, _⟩ := h.steps i lt
  exact ⟨_, _, pid, domain, t, (preserved h i (by omega)).1, call⟩

end Pilot.CustodyFrame

open Lean Elab Command in
#eval show CommandElabM Unit from liftTermElabM do
  LeanSVM.Verify.Hygiene.auditNamespace "Pilot.CustodyFrame."
