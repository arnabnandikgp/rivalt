import QuoteProof
import QuoteTrace
import Pilot.Proofs

/-! Link both successful confirmations to the gross, fee, limit and
little-endian return value read and written in the final step. -/
set_option autoImplicit false
namespace Pilot.QuoteGuard
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeFrame LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiInvokeAuto

structure Total (ix : LeanSVM.ByteSlice) (selected left right : Ptr) (s t : SvmState) : Prop where
  leftEq : left = s.readU64 (ix.ptr + 40)
  rightEq : right = s.readU64 (ix.ptr + 48)
  fee : (s.readU64 (selected + 32)).toNat ≤ (s.readU64 (ix.ptr + 80)).toNat
  limit : left.toNat + right.toNat + (s.readU64 (selected + 32)).toNat ≤ (s.readU64 (ix.ptr + 72)).toNat
  exactSum : (left + right + s.readU64 (selected + 32)).toNat =
    left.toNat + right.toNat + (s.readU64 (selected + 32)).toNat
  returned : t.returnData = u64ToLeBytes (left + right + s.readU64 (selected + 32))
  owner : t.returnDataProgramId = s.callerProgramId

private theorem total {ix : LeanSVM.ByteSlice} {selected left right : Ptr} {s t : SvmState}
    (run : finish ix selected left right s = .ok () t) : Total ix selected left right s t := by
  unfold finish at run
  simp only [bind_ok_iff, loadU64_ok_iff, require_ok_iff, stackAlloc_ok_iff, storeU64_ok_iff,
    Bool.and_eq_true, beq_iff_eq, UInt64.add_zero] at run
  obtain ⟨_, _, ⟨rfl, rfl⟩, _, _, ⟨rfl, rfl⟩, _, _, ⟨⟨l, r⟩, rfl⟩, _, _, ⟨rfl, rfl⟩,
    _, _, ⟨rfl, rfl⟩, _, _, ⟨rfl, rfl⟩, _, _, ⟨termsOk, rfl⟩, ptr, _, ⟨_, rfl⟩, _, _, rfl, sent⟩ := run
  have bounds := (accepts_iff ..).mp termsOk
  refine ⟨l, r, bounds.1, bounds.2, accepted_total _ _ _ _ _ termsOk, ?_, ?_⟩
  · unfold sysSetReturnData at sent
    split at sent <;> cases sent
    simp only [show (8 : UInt64).toNat = 8 from rfl, SvmState.readBytes_eq_memReadBytes,
      memReadBytes_8_eq_u64ToLeBytes, memReadU64_eq_readU64, SvmState.readU64_writeU64_same]
  · unfold sysSetReturnData at sent
    split at sent <;> cases sent
    rfl

def Pair (b₁ p₁ a b₂ p₂ b : Ptr) (ix : LeanSVM.ByteSlice) (s z : SvmState) : Prop :=
  ∃ (selected : Ptr) (t u v w : SvmState) (left right : Ptr) (l r : SvmState),
    programs a b s = .ok () t ∧
    stackAlloc 88 t = .ok selected u ∧
    Select.plan ix.ptr selected u = .ok () v ∧
    terms ix selected v = .ok () w ∧
    Confirmed b₁ p₁ a (ix.ptr + 104) w left l ∧
    Confirmed b₂ p₂ b (ix.ptr + 104 + 174) l right r ∧
    Total ix selected left right r z

set_option maxHeartbeats 700000 in
theorem pair {b₁ p₁ a b₂ p₂ b : Ptr} {ix : LeanSVM.ByteSlice} {s z : SvmState}
    (start : s.stackSp = stackCell)
    (one : Leg b₁ p₁ a (ix.ptr + 104)) (two : Leg b₂ p₂ b (ix.ptr + 104 + 174))
    (run : body b₁ p₁ a b₂ p₂ b ix s = .ok () z) :
    Pair b₁ p₁ a b₂ p₂ b ix s z := by
  unfold body at run
  obtain ⟨⟨⟩, t, programsOk, r₁⟩ := (bind_ok_iff ..).mp run
  obtain ⟨selected, u, alloc, r₂⟩ := (bind_ok_iff ..).mp r₁
  obtain ⟨⟨⟩, v, chosen, r₃⟩ := (bind_ok_iff ..).mp r₂
  obtain ⟨⟨⟩, w, agree, r₄⟩ := (bind_ok_iff ..).mp r₃
  have top := ((programs_local a b).2 _ _ _ programsOk).stack.trans start
  obtain ⟨out, eq⟩ := (stackAlloc_ok_iff ..).mp alloc
  have addr : selected = stackCell - 88 := by rw [out, top]; rfl
  have tmp := ((plan ix.ptr selected (by rw [addr]; decide)).2 _ _ _ chosen).stack
  have sw : w.stackSp = stackCell - 88 := by
    rw [((terms_local ix selected).2 _ _ _ agree).stack, tmp, eq]
    exact addr
  obtain ⟨left, l, aok, rem⟩ := confirmed one (by rw [sw]; decide) (by rw [sw]; decide) r₄
  have sl := aok.stack
  rw [sw] at sl
  obtain ⟨right, r, bok, done⟩ := confirmed two (by rw [sl]; decide) (by rw [sl]; decide) rem
  exact ⟨selected, t, u, v, w, left, right, l, r, programsOk, alloc, chosen, agree, aok, bok, total done⟩

end Pilot.QuoteGuard
